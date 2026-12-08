// Run with node --test tests/player_commands.test.cjs. Exercise the shipped
// decision bodies with fake engine services. Offline REDscript compilation
// separately checks engine signatures, types and menu callbacks.
const { test } = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const root = path.join(__dirname, '../r6/scripts/ArrestAndJail')

function method(file, name, args, globals) {
  const source = fs.readFileSync(path.join(root, file + '.reds'), 'utf8')
  const start = source.indexOf('func ' + name + '(')
  assert.ok(start >= 0, name)
  const open = source.indexOf('{', start)
  const close = source.indexOf('\n  }', open)
  assert.ok(close > open)
  const body = source.slice(open + 1, close)
    .replace(/\bn"/g, '"')
    .replace(/ as AAJPrisonWorld\b/g, '')
    .replace(/let (\w+): Int32;/g, 'let $1 = 0;')
    .replace(/let (\w+): (?:String|CName);/g, 'let $1 = "";')
    .replace(/switch (\w+) \{/g, 'switch ($1) {')
    .replace(/\bif ([^{\n]+(?:\n\s+\|\| [^{\n]+)*) \{/g, 'if ($1) {')
  return vm.runInNewContext('(function(' + args.join(',') + '){' + body + '})', globals)
}

test('facility admission observes live walls, a ready locked door, and consecutive landings', () => {
  const player = {GetWorldPosition: () => feet, GetVelocity: () => ({Z: speed})}
  const target = {X: 100, Y: 0, Z: 0}
  let feet = {...target}, speed = 0, floor = true, walls = 5, locked = true, open = false, ready = true
  const ps = {IsLogicReady: () => ready, IsLocked: () => locked, IsOpen: () => open}
  const door = {Resolve: id => id === 1 || id === 2 ? ps : null}
  const world = {SupportsLanding: () => floor, WallHits: () => walls}
  const env = {IsDefined: Boolean, AbsF: Math.abs, Equals: (a,b) => a === b,
    Vector4: {Distance: (a,b) => Math.hypot(a.X-b.X, a.Y-b.Y, a.Z-b.Z)},
    GameInstance: {GetScriptableServiceContainer: () => ({GetService: () => world})},
    AAJBookingArrival: {}}
  door.LockConfirmed = method('DoorBridge', 'LockConfirmed', ['id','locked'], env)
  door.CanWalkOut = method('DoorBridge', 'CanWalkOut', ['id'], env)
  world.CanEnter = method('PrisonWorld', 'CanEnter', ['player','facilityId','point'], env)
  world.StandingAtLanding = method('PrisonWorld', 'StandingAtLanding', ['player','point'], env)
  env.AAJBookingArrival.AtDestination = method('PrisonWorld', 'AtDestination', ['player','point'], env)
  const arrival = {landed: false, Observe: method('PrisonWorld', 'Observe', ['player','point','door','id','facilityId','fixedWorld'], env)}
  const poll = (id = 1, fixed = true) => arrival.Observe(player, target, door, id, 1, fixed)
  assert.equal(poll(), false)
  assert.equal(poll(2), false)
  assert.equal(poll(2), true)
  for (const interrupt of [
    value => { floor = !value }, value => { walls = value ? 4 : 5 },
    value => { open = value }, value => { locked = !value }, value => { ready = !value },
    value => { speed = value ? -1 : 0 }, value => { feet = {...target, Z: value ? 0.4 : 0} },
  ]) {
    interrupt(true); assert.equal(poll(2), false)
    interrupt(false); assert.equal(poll(2), false); assert.equal(poll(2), true)
  }
  assert.equal(poll(99), false)
  assert.equal(poll(), false)
  assert.equal(poll(1, false), true)
  feet = {...target, X: 103}
  assert.equal(poll(1, false), false)
  feet = {...target, X: 133}
  assert.equal(world.CanEnter(player, 1, target), false)
  locked = false
  assert.equal(door.LockConfirmed(1, false), true)
  assert.equal(door.CanWalkOut(1), false)
  open = true
  assert.equal(door.CanWalkOut(1), true)
  assert.equal(door.CanWalkOut(99), false)
})

function fixture(balance = 80000, debt = 0, phase = 0) {
  const facts = new Map()
  const q = {
    GetFact: key => facts.get(key) ?? 0,
    SetFact: (key, value) => facts.set(key, value),
    GetFactStr: key => facts.get(key) ?? 0,
  }
  const set = (key, value) => q.SetFact('arrest_jail_v1_' + key, value)
  set('debt', debt)
  set('phase', phase)
  const wallet = {
    calls: 0, queries: 0, balance, reject: false,
    GetItemQuantity() { this.queries++; return this.balance },
    RemoveItem(player, id, amount) {
      assert.ok(amount > 0 && amount <= this.balance)
      this.calls++
      if (this.reject) return false
      this.balance -= amount
      return true
    },
  }
  const player = { GetGame: () => ({}) }
  const env = {
    Max: Math.max, Min: Math.min, Equals: (a, b) => a === b,
    IsNameValid: Boolean, IsDefined: Boolean,
    MarketSystem: { Money: () => 'Items.money' },
    GameInstance: { GetQuestsSystem: () => q, GetTransactionSystem: () => wallet },
  }
  const commit = method('DebtPayment', 'CommitBooking', ['player', 'free'], env)
  const settle = method('DebtPayment', 'Settle', ['player', 'context', 'paid', 'remaining'], env)
  return { player, wallet, set, q, env, commit: free => commit(player, free),
    pay: (context = {}) => settle(player, context, 0, 0),
    totals: () => [wallet.balance, q.GetFact('arrest_jail_v1_debt'), wallet.calls] }
}

test('manual payment settles only the loaded debt, once', () => {
  for (const [balance, debt, after, owed, calls] of [
    [80000, 0, 80000, 0, 0], [80000, 2500, 77500, 0, 1],
    [80000, 81000, 0, 1000, 1], [0, 1200, 0, 1200, 0], [80000, -5, 80000, 0, 0],
  ]) {
    const f = fixture(balance, debt)
    assert.equal(f.pay(), 'AAJ-UI-068')
    assert.equal(f.pay(), 'AAJ-UI-068')
    assert.deepEqual(f.totals(), [after, owed, calls])
  }
  const f = fixture(80000, 3000)
  for (const [phase, context] of [[3, {}], [2, {}], [1, {transferPending: true}]]) {
    f.set('phase', phase)
    assert.equal(f.pay(context), 'AAJ-UI-066')
    assert.deepEqual(f.totals(), [80000, 3000, 0])
  }
  f.wallet.reject = true
  f.set('phase', 2)
  assert.equal(f.pay({releaseAttemptFinished: true}), 'AAJ-UI-067')
  assert.deepEqual(f.totals(), [80000, 3000, 1])
})

test('admission commits the paid amount and phase once, including a free admission', () => {
  for (const [balance, fine, free, paid, after, debt] of [
    [80000, 1000, false, 1000, 79000, 700],
    [80000, 0, true, 0, 80000, 700], [80000, 0, false, 0, 80000, 700],
    [300, 1000, false, 300, 0, 1400], [0, 1000, false, 0, 0, 1700],
  ]) {
    const f = fixture(balance, 700, 3)
    f.set('fine', fine)
    assert.equal(f.commit(free), paid)
    assert.equal(f.q.GetFact('arrest_jail_v1_paid'), paid)
    assert.equal(f.q.GetFact('arrest_jail_v1_phase'), 1)
    assert.equal(f.commit(free), -2)
    assert.deepEqual(f.totals(), [after, debt, paid > 0 ? 1 : 0])
    if (free) assert.equal(f.wallet.queries, 0)
  }
  const f = fixture(80000, 700, 3)
  f.set('fine', 3000)
  f.wallet.reject = true
  assert.equal(f.commit(false), -1)
  assert.equal(f.q.GetFact('arrest_jail_v1_phase'), 3)
  assert.deepEqual(f.totals(), [80000, 700, 1])
  const overflow = fixture(0, 2147483647, 3)
  overflow.set('fine', 1)
  assert.equal(overflow.commit(false), -1)
  assert.deepEqual(overflow.totals(), [0, 2147483647, 0])
})

test('menu selections, session switches, recovery and controller availability', () => {
  const f = fixture()
  const log = []
  const sleep = {
    Active: method('OwnedSleep', 'Active', ['quests'], f.env),
    Abort: method('OwnedSleep', 'Abort', ['quests'], f.env),
  }
  const cuffs = { CuffAction: (p, id) => { log.push(id); return 'equipped' },
    SetPanelBlindfold: (p, wear) => wear ? 'mask_equipped' : 'mask_removed' }
  const apply = method('RestraintCommands', 'Apply', ['player', 'command', 'itemsUnavailable'],
    {...f.env, AAJPrisonRestrictions: {Get: () => cuffs}})
  const handlers = {
    player: f.player, origin: 4, ready: true, blocked: false, reason: '',
    CurrentSession() { return this.origin },
    CheckCommand(context) { context.controllerReady = this.ready; context.blocked = this.blocked },
    Unavailable(player, allowSleep) { return allowSleep ? '' : this.reason },
    Notice(player, key) { log.push(key) },
    OnRestraintChange() { log.push('sync') },
    OnControllerCommand(command) { log.push(command) },
    CancelMenuSelection() { this.selection = null },
    Execute: method('Session', 'Execute', ['command', 'origin', 'fromOverlay', 'keyPress'], {
      ...f.env, AAJCommandContext: class {}, AAJOwnedSleep: sleep,
      AAJRestraintCommands: {Apply: apply}, AAJDebtPayment: {Settle: () => f.pay()},
    }),
    finish: method('Session', 'FinishMenuSelection', ['selection'], f.env),
  }
  handlers.selection = {origin: 4, command: 'surrender'}
  const click = handlers.selection
  handlers.finish(click); handlers.finish(click)
  assert.deepEqual(log.splice(0), ['surrender'])
  handlers.selection = click; handlers.origin = 5; handlers.finish(click)
  handlers.blocked = true; handlers.Execute('pay', 5, false)
  handlers.blocked = false; handlers.reason = 'AAJ-UI-106'
  handlers.Execute('pay', 5, false, true)
  handlers.reason = ''
  assert.deepEqual(log, [])
  handlers.ready = false
  handlers.Execute('surrender', 5, false); handlers.Execute('pay', 5, false)
  assert.deepEqual(log.splice(0), ['AAJ-UI-297', 'AAJ-UI-068'])
  for (const [action, id] of ['giveCuffs','giveKey','wearCuffs','unlock','removeCuffs'].map((s, i) => [s, i+1])) {
    handlers.Execute(action, 5, false)
    assert.deepEqual(log.splice(0), [id, 'sync', 'AAJ-UI-130'])
  }
  assert.equal(apply(f.player, 'giveKey', true), 'AAJ-UI-271')
  assert.equal(apply(f.player, 'wearMask', false), 'AAJ-UI-290')
  assert.equal(apply(f.player, 'removeMask', false), 'AAJ-UI-291')
  handlers.reason = 'AAJ-UI-107'
  f.q.SetFact('aaj_lab_sleep_busy', 1)
  handlers.Execute('emergency', 5, false)
  assert.equal(f.q.GetFact('aaj_lab_sleep_abort'), 1)
  assert.equal(f.q.GetFact('aaj_lab_sleep_settled'), 1)
  assert.deepEqual(log, ['AAJ-UI-157'])
  assert.deepEqual(f.totals(), [80000, 0, 0])
})

test('owned sleep bypasses only the scene tier and high-level gates', () => {
  const f = fixture()
  const flags = {}
  const names = ['UI_System', 'PhotoMode', 'Braindance', 'PlayerStateMachine', 'UI_ActiveVehicleData']
  const defs = Object.fromEntries(names.map(name => [name, new Proxy({}, {
    get: (_, key) => name + '.' + key,
  })]))
  const board = {GetBool: key => Boolean(flags[key]), GetInt: key => flags[key] ?? 0}
  const player = {...f.player, IsDeadNoStatPool: () => flags.dead, IsReplacer: () => flags.replacer,
    IsJohnnyReplacer: () => flags.johnny, GetEntityID: () => 1}
  const gate = method('Session', 'Unavailable', ['player','allowSleep'], {
    ...f.env, GetAllBlackboardDefs: () => defs,
    GameInstance: {...f.env.GameInstance,
      GetBlackboardSystem: () => ({Get: () => board, GetLocalInstanced: () => flags.missing ? null : board}),
      GetTimeSystem: () => ({IsPausedState: () => flags.paused, IsTimeDilationActive: () => flags.tutorial}),
      GetPlayerSystem: () => ({GetPossessedByJohnnyFactName: () => 'possessed'}),
    },
    VehicleComponent: {IsMountedToVehicle: () => flags.mounted},
    StatusEffectSystem: {ObjectHasStatusEffectWithTag: () => flags.cyberspace},
  })
  assert.equal(gate(player, false), '')
  for (const flag of ['dead','replacer','johnny','paused','tutorial','mounted','missing','cyberspace',
    'UI_System.IsInMenu','UI_System.CircularBlurEnabled','PhotoMode.IsActive','Braindance.IsActive']) {
    flags[flag] = true
    assert.ok(gate(player, false), flag)
    assert.ok(gate(player, true), flag)
    delete flags[flag]
  }
  f.q.SetFact('possessed', 1)
  assert.equal(gate(player, true), 'AAJ-UI-110')
  f.q.SetFact('possessed', 0)
  for (const flag of ['PlayerStateMachine.SceneTier','PlayerStateMachine.HighLevel']) {
    flags[flag] = 4
    assert.equal(gate(player, false), 'AAJ-UI-107')
    assert.equal(gate(player, true), '')
    delete flags[flag]
  }
})
