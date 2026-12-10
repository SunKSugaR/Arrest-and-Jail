// Run with node --test tests/player_commands.test.cjs. Exercise the shipped
// decision bodies with fake engine services. Offline REDscript compilation
// separately checks engine signatures, types and menu callbacks.
const { test } = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const root = path.join(__dirname, '../r6/scripts/ArrestAndJail')

function method(file, name, args, globals, owner) {
  const source = fs.readFileSync(path.join(root, file + '.reds'), 'utf8')
  const start = source.indexOf('func ' + name + '(', owner ? source.indexOf('class ' + owner + ' ') : 0)
  assert.ok(start >= 0, name)
  const open = source.indexOf('{', start)
  let depth = 1, close = open + 1
  while (depth && close < source.length) {
    if (source[close] === '{') depth++
    if (source[close] === '}') depth--
    close++
  }
  close--
  assert.ok(close > open)
  const body = source.slice(open + 1, close)
    .replace(/^\s*\/\/.*$/gm, '')
    .replace(/\b[nt]"/g, '"')
    .replace(/IntEnum<EInputKey>\(/g, '(')
    .replace(/ as \w+\b/g, '')
    .replace(/Cast<(?:Float|Int32|Uint32)>\(/g, '(')
    .replace(/let (\w+): ref<\w+>;/g, 'let $1 = null;')
    .replace(/let (\w+): array<(?:\w+|wref<\w+>)>;/g, 'let $1 = [];')
    .replace(/let (\w+): array<TweakDBID> = /g, 'let $1 = ')
    .replace(/for (\w+) in ([^{]+) \{/g, 'for (let $1 of $2) {')
    .replace(/\b(\d+)u\b/g, '$1')
    .replace(/let (\w+): Transform;/g, 'let $1 = {};')
    .replace(/let (\w+): Int32;/g, 'let $1 = 0;')
    .replace(/let (\w+): (?:String|CName);/g, 'let $1 = "";')
    .replace(/switch ([\w.]+) \{/g, 'switch ($1) {')
    .replace(/\b(if|while) ([^{]+?) \{/g, '$1 ($2) {')
  return vm.runInNewContext('(function(' + args.join(',') + '){' + body + '})', globals)
}

test('legacy bed cleanup waits for the scene and device retirement before clearing the save', () => {
  const f = fixture()
  const notices = []
  let retired = false
  const owner = {RetireLegacyLab: () => retired}
  const env = {...f.env, GameInstance: {GetScriptableSystemsContainer: () => ({Get: () => owner})},
    AAJOwnedSleep: {Abort: q => q.SetFact('aaj_lab_sleep_abort',1)},
    AAJSession: {Get: () => ({GameplayNotice: key => notices.push(key)})}}
  const cleanup = method('SentenceRuntime','Cleanup',['player','q','allowed'],env,'AAJLegacySleep')
  const tick = (allowed = true) => cleanup(f.player,f.q,allowed)
  f.set('lab_enabled',1)
  f.q.SetFact('aaj_lab_sleep_request',1)
  assert.equal(tick(),false)
  assert.equal(tick(),false)
  assert.deepEqual(notices,['AAJ-UI-157'])
  f.q.SetFact('aaj_lab_sleep_abort',0)
  f.q.SetFact('aaj_lab_sleep_request',0)
  assert.equal(tick(),false)
  retired = true
  assert.equal(tick(false),false)
  assert.equal(f.q.GetFact('arrest_jail_v1_lab_enabled'),1)
  assert.equal(tick(),true)
  assert.equal(f.q.GetFact('arrest_jail_v1_lab_enabled'),0)
  assert.equal(f.q.GetFact('aaj_lab_sleep_settled'),1)
  assert.equal(tick(),true)
  assert.deepEqual(notices,['AAJ-UI-157','AAJ-UI-158'])
})

test('native restraint checks cover slot order, missing records and combat tags without CET', () => {
  const slot = 'AttachmentSlots.AAJHandcuffs', wrist = 'OutfitSlots.WristRight'
  let slots = [slot], wardrobe = false, missing, savable, tagged
  const env = {IsDefined:Boolean, ArraySize:a=>a.length, ArrayLast:a=>a.at(-1), ArrayContains:(a,v)=>a.includes(v),
    TweakDBInterface:{
      GetRecord:id=>id!==missing, GetAttachmentSlotRecord:()=>wardrobe, GetForeignKeyArray:()=>slots,
      GetStatusEffectRecord:id=>id===missing ? null : {Savable:()=>id===savable,GameplayTags:()=>id===tagged?['NoQuickHacks']:[]}
    }, AAJHandcuffEquipment:{}}
  env.AAJHandcuffEquipment.HasWardrobeSlot=method('Handcuffs','HasWardrobeSlot',[],env)
  const items=method('Handcuffs','RecordsReady',[],env)
  const effects=method('RestrictionRecords','RecordsReady',[],env)
  assert.ok(items() && effects())
  wardrobe=true; assert.equal(items(),false)
  slots=[slot,wrist]; assert.equal(items(),true)
  slots=[wrist,slot]; assert.equal(items(),false)
  slots=[]; assert.equal(items(),false)
  slots=[slot,wrist]; missing='Items.AAJHandcuffKey'; assert.equal(items(),false)
  missing='AAJ.PrisonNoWeapons'; assert.equal(effects(),false)
  missing=null; savable='AAJ.PrisonNoCombat'; assert.equal(effects(),false)
  savable=null; tagged='AAJ.PrisonNoCyberware'; assert.equal(effects(),false)
  tagged='AAJ.PrisonNoScanning'; assert.equal(effects(),true)
})

test('taking off the issued blindfold releases its outfit mirror only once', () => {
  const gear = {maskItem: 'issued', outfitMaskApplied: false, previousOutfitEyes: null}
  const player = {GetGame: () => ({})}
  let face = null, outfit = 'glasses', blocked = false
  const equipment = {GetItemInEquipSlot: () => face}
  const outfits = {IsActive: () => true, IsOccupied: () => Boolean(outfit), IsEquipped: id => id === outfit,
    EquipItem(id) {
      if (blocked) return false
      outfit = id
      return true
    }}
  const env = {IsDefined: Boolean, AAJIsMask: item => ['issued', 'personal'].includes(item),
    EquipmentSystem: {GetData: () => equipment}, gamedataEquipmentArea: {Face: 'Face'},
    GameInstance: {GetScriptableSystemsContainer: () => ({Get: () => gear}),
      GetTransactionSystem: () => ({GetItemData: () => null})},
    TDBID: {None: () => null, IsValid: Boolean}, ItemID: {IsValid: Boolean, GetTDBID: id => id,
      FromTDBID: id => id, CreateQuery: id => id},
    GetPlayer: () => player, wrappedMethod: request => { face = request.itemID },
    OutfitSystem: {GetInstance: () => outfits}, AAJAttachedItem: () => outfit, AAJClearDetachedMask() {}}
  env.AAJSyncOutfitMask = method('BlindfoldClothing', 'AAJSyncOutfitMask',
    ['gear','player','wear','panelRemoval','faceItem'], env)
  const sync = method('BlindfoldClothing', 'AAJReleaseDetachedOutfitMask', ['player'], env)
  env.AAJReleaseDetachedOutfitMask = sync
  const equip = method('BlindfoldClothing', 'OnGameplayEquipRequest', ['request'], env).bind(equipment)
  equip({owner: player, itemID: 'issued'})
  assert.equal(outfit, 'issued')
  assert.equal(gear.previousOutfitEyes, 'glasses')
  face = null
  blocked = true
  sync(player)
  assert.equal(gear.outfitMaskApplied, true)
  blocked = false
  sync(player)
  assert.equal(outfit, 'glasses')
  assert.equal(gear.maskItem, 'issued')
  outfit = 'issued' // The player selects the same item again in the wardrobe.
  sync(player)
  assert.equal(outfit, 'issued')
  outfit = 'glasses'
  equip({owner: player, itemID: 'personal'})
  assert.equal(outfit, 'personal')
  outfit = 'different glasses'
  equip({owner: player, itemID: 'goggles'})
  assert.equal(outfit, 'different glasses')
  assert.equal(gear.maskItem, 'issued')
})

test('the inventory puppet gains a missing face preview and respects outfit eyewear', () => {
  const base = 'AttachmentSlots.Eyes', outfit = 'OutfitSlots.Eyes'
  const player = {GetGame: () => ({})}, puppet = {}, slots = new Map(), copies = new Set()
  let source = 'mask', occupied = false, hidden = false
  const ts = {
    GetItemInSlot: (_, slot) => slots.has(slot) && {GetItemID: () => slots.get(slot)},
    GetActiveItemInSlot: () => occupied && 'mask',
    CreatePreviewItemID: id => 'preview/' + id,
    HasItem: (_, id) => copies.has(id),
    GivePreviewItemByItemID: (_, id) => copies.add('preview/' + id),
    AddItemToSlot: (_, slot, id) => slots.set(slot, id),
    RemoveItemFromSlot: (_, slot) => slots.delete(slot),
    RemoveItem: (_, id) => copies.delete(id)}
  const env = {IsDefined: Boolean, gameEItemIDFlag: {Preview: 1}, gamedataEquipmentArea: {Face: 'Face'},
    ItemID: {IsValid: Boolean, None: () => null, HasFlag: id => id.startsWith('preview/'),
      FromTDBID: id => id, GetTDBID: id => id},
    AAJIsMask: id => id === 'mask' || id === 'preview/mask', AAJOutfitEyesOccupied: () => occupied,
    TweakDBInterface: {GetAttachmentSlotRecord: () => true},
    GameInstance: {GetTransactionSystem: () => ts}, EquipmentSystem: {
      GetData: () => ({IsSlotHidden: () => hidden}), GetInstance: () => ({GetActiveVisualItem: () => source})}}
  env.AAJSetPreviewItem = method('BlindfoldClothing', 'AAJSetPreviewItem', ['ts','puppet','slot','current','source'], env)
  const sync = method('BlindfoldClothing', 'AAJSyncBlindfoldPreview', ['puppet','player'], env)
  sync(puppet, player)
  assert.equal(slots.get(base), 'preview/mask')
  source = 'glasses'
  sync(puppet, player)
  assert.equal(slots.get(base), 'preview/glasses')
  assert.equal(copies.has('preview/mask'), false)
  source = 'mask'
  sync(puppet, player)
  occupied = true
  sync(puppet, player)
  assert.equal(slots.has(base), false)
  assert.equal(slots.get(outfit), 'preview/mask')
  occupied = false
  hidden = true
  sync(puppet, player)
  assert.equal(slots.size, 0)
})

test('booking tolerates asynchronous combat effects and still reports persistent failures', () => {
  const effects = ['combat', 'weapons', 'cyberware', 'gadgets']
  const active = new Set(['combat'])
  const requests = []
  let now = 0, missingRecord
  const env = {
    IsDefined: Boolean,
    TweakDBInterface: {GetStatusEffectRecord: effect => effect !== missingRecord},
    StatusEffectSystem: {ObjectHasStatusEffect: (_, effect) => active.has(effect)},
    StatusEffectHelper: {ApplyStatusEffect: (_, effect) => requests.push(effect)},
  }
  const bridge = {combat: true, effectDeadline: 0, Effects: () => effects, Now: () => now,
    RemoveEffects: () => active.clear()}
  const sync = method('PrisonRestrictions', 'SyncCombatEffects', [], env).bind(bridge)
  assert.equal(sync(), true)
  assert.equal(bridge.ready, false)
  assert.deepEqual(requests, effects.slice(1))
  assert.equal(active.has('combat'), true)
  for (const effect of requests) active.add(effect)
  now = 0.5
  assert.equal(sync(), true)
  assert.equal(bridge.ready, true)
  active.delete('weapons')
  now = 5
  assert.equal(sync(), true)
  now = 6
  assert.equal(sync(), false)
  assert.equal(active.size, 3)
  active.add('weapons')
  assert.equal(sync(), true)
  missingRecord = 'gadgets'
  assert.equal(sync(), false)
  assert.equal(active.size, 0)
  bridge.combat = false
  assert.equal(sync(), true)
})

class Vec4 { constructor(X, Y, Z, W) { Object.assign(this, {X, Y, Z, W}) } }
const lidarEnv = {Vector4: Vec4, MaxF: Math.max, ClampF: (v, lo, hi) => Math.max(lo, Math.min(v, hi)),
  ArraySize: a => a.length, ArrayPush: (a, v) => a.push(v),
  AAJBlindfold: {Capacity: () => 3}}

test('blindfold LiDAR projects world offsets with depth and rejects points behind the camera', () => {
  const project = method('Blindfold','ProjectPoint',['offset','forward','right','up','tanHalf','aspect'],lidarEnv)
  const f = new Vec4(0,1,0,0), r = new Vec4(1,0,0,0), u = new Vec4(0,0,1,0)
  const centre = project(new Vec4(0,4,0,0), f, r, u, 0.5, 2)
  assert.deepEqual([centre.X, centre.Y, centre.Z, centre.W], [0, 0, 4, 1])
  // At depth 2 and tan 0.5 the screen edge is 1 m up and 2 m right (aspect 2).
  const corner = project(new Vec4(2,2,1,0), f, r, u, 0.5, 2)
  assert.deepEqual([corner.X, corner.Y, corner.W], [1, 1, 1])
  // The same lateral offset moves twice as far on screen at half the depth: parallax.
  const near = project(new Vec4(1,1,0,0), f, r, u, 0.5, 2), far = project(new Vec4(1,2,0,0), f, r, u, 0.5, 2)
  assert.equal(near.X, 2 * far.X)
  assert.equal(project(new Vec4(0,-1,0,0), f, r, u, 0.5, 2).W, 0)
  assert.equal(project(new Vec4(0,0.01,0,0), f, r, u, 0.5, 2).W, 0)
})

test('blindfold LiDAR memory is capped and forgets the oldest point first', () => {
  const mask = {points: [], kinds: [], nextPoint: 0}
  const remember = method('Blindfold','Remember',['point','kind'],lidarEnv).bind(mask)
  for (const id of [1, 2, 3, 4, 5]) remember(id, id % 2)
  assert.deepEqual(mask.points, [4, 5, 3])
  remember(6, 2)
  remember(7, 3)
  assert.deepEqual(mask.points, [7, 5, 6])
  assert.deepEqual(mask.kinds, [3, 1, 2], 'each point keeps its own category')
})

test('blindfold LiDAR points dim with age and distance but never vanish before overwrite', () => {
  const opacity = method('Blindfold','PointOpacity',['age','distance','range'],lidarEnv)
  const size = method('Blindfold','PointSize',['distance'],lidarEnv)
  assert.equal(opacity(0, 0, 4), 1)
  assert.ok(opacity(10, 1, 4) < opacity(1, 1, 4))
  assert.ok(opacity(1, 3, 4) < opacity(1, 1, 4))
  assert.ok(opacity(600, 50, 4) > 0)
  assert.ok(size(0.5) > size(4) && size(0) <= 9 && size(100) >= 2)
})

test('blindfold LiDAR skips ink work while the camera is still and keeps people behind walls hidden', () => {
  const same = method('Blindfold','SameView',['eye','lastEye','forward','lastForward','up','lastUp'],lidarEnv)
  const o = new Vec4(1,2,3,0), f = new Vec4(0,1,0,0), u = new Vec4(0,0,1,0)
  assert.equal(same(o, o, f, f, u, u), true)
  assert.equal(same(new Vec4(1,2,3.01,0), o, f, f, u, u), false)
  const turned = new Vec4(Math.sin(0.01), Math.cos(0.01), 0, 0)
  assert.equal(same(o, o, turned, f, u, u), false)
  const visible = method('Blindfold','BodyVisible',['blocked','hitDistance','sampleDistance'],lidarEnv)
  assert.equal(visible(false, 0, 3), true)
  assert.equal(visible(true, 1.5, 3), false, 'a wall in front hides the body sample')
  assert.equal(visible(true, 2.9, 3), true, 'hitting the person or their own capsule still counts')
  const facing = method('Blindfold','FacingOffset',['offset','toSample'],lidarEnv)
  const flipped = facing(new Vec4(0,1,0,0), new Vec4(0,5,0,0))
  assert.deepEqual([flipped.X, flipped.Y, flipped.Z], [-0, -1, -0])
  assert.equal(facing(new Vec4(0,-1,0,0), new Vec4(0,5,0,0)).Y, -1)
})

test('blindfold LiDAR colours categories, senses every third frame and weights limbs by surface', () => {
  const kinds = {KindWorld: () => 0, KindPerson: () => 1, KindVehicle: () => 2, KindInteractive: () => 3, SenseStride: () => 3}
  const env = {...lidarEnv, HDRColor: function (r, g, b, a) { Object.assign(this, {r, g, b, a}) }, AAJBlindfold: kinds}
  const color = method('Blindfold','KindColor',['kind'],env)
  const tints = [0, 1, 2, 3].map(k => JSON.stringify(color(k)))
  assert.equal(new Set(tints).size, 4)
  assert.equal(JSON.stringify(color(9)), tints[0])
  const sense = method('Blindfold','SenseFrame',['frame'],env)
  assert.deepEqual([1, 2, 3, 4, 5, 6, 7].map(sense), [true, false, false, true, false, false, true])
  const pick = method('Blindfold','PickSegment',['weights','roll'],env)
  assert.deepEqual([0, 0.99, 1, 3.5, 9.99, 10].map(r => pick([1, 4, 10], r)), [0, 0, 1, 1, 2, 2])
})

test('blindfold LiDAR frames stop when sensing stops or a newer loop starts', () => {
  let scheduled = 0
  const mask = {sensing: false, frameGeneration: 0, field: {SetVisible(v) { this.visible = v }},
    ScheduleFrame() { scheduled++ }}
  const start = method('Blindfold','StartSensing',[],{IsDefined: Boolean}).bind(mask)
  const stop = method('Blindfold','StopSensing',[],{IsDefined: Boolean}).bind(mask)
  start(); start()
  assert.equal(scheduled, 1)
  assert.equal(mask.field.visible, true)
  const first = mask.frameGeneration
  stop()
  assert.notEqual(mask.frameGeneration, first)
  assert.equal(mask.field.visible, false)
  start()
  assert.equal(scheduled, 2)
  assert.notEqual(mask.frameGeneration, first)
})

test('ordinary custody includes keys in the property ledger and leaves personal cuffs loose', () => {
  let facility = 1, restraint = 0, equipped = true, blocked = true
  const facts = {aaj_cuff_manual: 1, aaj_wardrobe_cuffs: 1}
  const q = {SetFact: (k, v) => { facts[k] = v }, GetFact: k => k.endsWith('facilityId') ? facility : restraint}
  const player = {GetGame() {}}
  const original = {GetID: () => 'Items.AAJHandcuffs'}, key = {GetID: () => 'Items.AAJHandcuffKey', GetItemType() {}}
  const withdrawn = []
  const env = {
    GameInstance: {GetQuestsSystem: () => q, GetTransactionSystem: () => ({GetItemList: (_, list) => !!list.push(original, key)})},
    ItemID: {GetTDBID: id => id, HasFlag: () => false}, gameEItemIDFlag: {Preview: 1},
    MarketSystem: {Money: () => 'money'}, RPGManager: {GetItemCategory() {}},
    AAJPrisonRestrictions: {Get: () => ({CuffsLocked: () => equipped, Reset: () => { equipped = false }})},
    AAJHandcuffEquipment: {IsEquipped: () => equipped}, AAJWithdrawOutfitCuffs: (_, id) => {withdrawn.push(id); return !blocked}
  }
  const protect = method('Custody', 'Protection', ['player', 'data', 'enrolling'], env)
  const personal = method('Custody', 'PersonalCuffPolicy', ['q'], env)
  const uncuff = method('Custody', 'UncuffPersonalGear', ['player'], env)
  const ledger = {Pending: () => true, entries: [{item: original.GetID()}]}
  assert.equal(protect(player, key, true), '')
  assert.equal(personal(q), true)
  assert.equal(uncuff.call(ledger, player), false)
  assert.deepEqual(facts, {aaj_cuff_manual: 0, aaj_wardrobe_cuffs: 1})
  blocked = false
  assert.equal(uncuff.call(ledger, player), true)
  assert.equal(equipped, false)
  assert.equal(facts.aaj_wardrobe_cuffs, 0)
  assert.ok(withdrawn.every(id => id === original.GetID()))
  restraint = 1
  assert.equal(personal(q), false)
  facility = 2
  assert.equal(protect(player, key, true), 'confiscated_key')
})

test('recapture waits for blindfold, outfit and HUD attachment, then reports a lasting failure', () => {
  let now = 10, fitted = false, hud = true, required = true, record = true
  const env = {
    IsDefined: Boolean, Equals: (a,b) => a === b, NotEquals: (a,b) => a !== b,
    GameInstance: {GetScriptableSystemsContainer: () => ({Get: () => ({FitBlindfold: () => fitted})})},
    TweakDBInterface: {GetItemRecord: () => record},
    AAJBlindfoldWorn: () => false,
    AAJBlindfold: class {Update() {return hud} Remove() {}},
  }
  const bridge = {player: {GetGame() {}}, BlindfoldRequired: () => required, PoseSuspended: () => false,
    Now: () => now, blindfoldDeadline: 0}
  const sync = method('PrisonRestrictions', 'SyncBlindfold', [], env).bind(bridge)
  assert.equal(sync(), true)
  assert.equal(bridge.blindfoldStatus, 'equipping')
  now += 0.5
  fitted = true
  assert.equal(sync(), true)
  assert.equal(bridge.blindfoldDeadline, 0)
  hud = false
  assert.equal(sync(), true)
  assert.equal(bridge.blindfoldStatus, 'waiting_for_hud')
  now += 2
  assert.equal(sync(), false)
  hud = true
  assert.equal(sync(), true)
  fitted = false
  assert.equal(sync(), true)
  now += 2
  assert.equal(sync(), false)
  required = false
  assert.equal(sync(), true)
  assert.equal(bridge.blindfoldDeadline, 0)
  required = true
  record = false
  assert.equal(sync(), false)
  assert.equal(bridge.blindfoldStatus, 'unavailable')
})

test('a pending cuff mesh waits for its spawn deadline without masking other failures', () => {
  let status = 'equipped_mesh_pending', combat = true, mask = true
  const cuff = {Update() { this.status = status; return false }, Failed: () => status === 'spawn_failed'}
  const bridge = {handcuffs: true, cuffs: cuff, cuffError: '', player: {GetGame() {}},
    SyncCombatEffects: () => combat, SyncBlindfold: () => mask, SetPolice() {}, PoseSuspended: () => false,
    EnforceEmptyHands() {}, InScope: () => true}
  const env = {IsDefined: Boolean, NotEquals: (a,b) => a !== b,
    GameInstance: {GetQuestsSystem: () => ({SetFactStr() {}})}}
  const sync = method('PrisonRestrictions', 'Reconcile', [], env).bind(bridge)
  assert.equal(sync(), true)
  combat = false
  assert.equal(sync(), false)
  combat = true; mask = false
  assert.equal(sync(), false)
  mask = true; status = 'equip_failed'
  assert.equal(sync(), false)
  status = 'spawn_failed'
  assert.equal(sync(), false)
  assert.equal(bridge.cuffError, 'spawn_failed')
})

test('update checks compare numeric releases and ignore previews and malformed responses', () => {
  const env = {
    AAJUpdateCheck: {}, StrSplit: (s, sep) => s.split(sep),
    StrBeforeFirst: (s, sep) => s.split(sep)[0], StringToInt: s => Number.parseInt(s, 10),
    IntToString: String, ArraySize: a => a.length, ArrayPush: (a, n) => a.push(n),
    ArrayClear: a => { a.length = 0 }, NotEquals: (a, b) => a !== b,
  }
  env.AAJUpdateCheck.Components = method('UpdateCheck', 'Components', ['version'], env)
  const compare = method('UpdateCheck', 'Compare', ['remote', 'installed'], env)
  assert.equal(compare('1.10.0', '1.9.9'), 'AAJ-UI-321')
  assert.equal(compare('1.0.0', '1.0.0-preview.4'), 'AAJ-UI-321')
  assert.equal(compare('1.0.0', '1.0.0'), 'AAJ-UI-322')
  assert.equal(compare('0.10.2', '1.0.0'), 'AAJ-UI-322')
  assert.equal(compare('2.0.0-preview.1', '1.0.0'), 'AAJ-UI-325')
  for (const remote of ['', '1.2', '1.2.3.4', '1.2.03', '1.2.-1', '<b>2.0.0</b>']) {
    assert.equal(compare(remote, '1.0.0'), 'AAJ-UI-323')
  }
})

test('RedHttpClient delivers the Nexus main file to the registered callback without extra data', () => {
  const source = fs.readFileSync(path.join(root, 'UpdateCheck.reds'), 'utf8')
  const registration = source.match(/HttpCallback\.Create\(this, n"(\w+)"\)/)
  assert.ok(registration)
  assert.ok(source.includes('cb func ' + registration[1] + '(response: ref<HttpResponse>)'))
  const env = { IsDefined: Boolean, IntToString: String }
  const receive = method('UpdateCheck', registration[1], ['response'], env)
  const replies = []
  const request = {owner: {Finish: (_, version, source) => replies.push([version, source])}}
  const version = {IsString: () => true, GetString: () => '1.0.0-preview.1'}
  const mod = {GetKey: key => key === 'version' && version}
  const rootObject = {GetKey: key => key === 'data' && mod}
  receive.call(request, {GetStatusCode: () => 200, GetJson: () => rootObject})
  receive.call(request, {GetStatusCode: () => 200, GetJson: () => null})
  receive.call(request, {GetStatusCode: () => 503})
  receive.call(request, null)
  assert.deepEqual(replies, [['1.0.0-preview.1', 'HTTP 200'], ['', 'HTTP 200'], ['', 'HTTP 503'], ['', 'network']])
})

test('automatic checks default on and keep the global choice across older saves and relaunch', () => {
  const source = fs.readFileSync(path.join(root, 'UpdateCheck.reds'), 'utf8')
  assert.match(source, /private persistent let autoCheckDisabled: Bool;/)
  let sends = 0
  const service = {Available: () => true, Check() { this.attempted = true; sends++ }}
  for (const name of ['Enabled', 'Toggle', 'Reset', 'OnAttach']) {
    service[name] = method('UpdateCheck', name, [], {})
  }
  const attach = () => { service.Reset(); service.OnAttach() }
  attach()
  assert.equal(service.Enabled(), true)
  assert.equal(sends, 1)
  service.Toggle()
  attach()
  assert.equal(service.Enabled(), false)
  assert.equal(sends, 1)
  const relaunched = {...service, autoCheckDisabled: service.autoCheckDisabled}
  relaunched.Reset(); relaunched.OnAttach()
  assert.equal(relaunched.Enabled(), false)
  relaunched.Toggle()
  relaunched.Reset(); relaunched.OnAttach()
  assert.equal(relaunched.Enabled(), true)
  assert.equal(sends, 3)
})

test('manual update checks work with automatic checks off and ignore stale replies', () => {
  let sends = 0
  const env = {
    IsDefined: Boolean, Equals: (a, b) => a === b,
    AAJUpdateRequest: class { Send() { sends++ } },
    GetGameInstance: () => ({}), GameInstance: {GetDelaySystem: () => ({DelayCallback() {}})},
    AAJUpdateCheck: {InstalledVersion: () => '1.0.0', Compare: () => 'AAJ-UI-321'},
  }
  const service = {Available: () => true, Enabled: () => false}
  for (const [name, args] of [['Reset', []], ['OnAttach', []], ['Check', []], ['Finish', ['request', 'version']]]) {
    service[name] = method('UpdateCheck', name, args, env)
  }
  service.OnAttach()
  assert.equal(sends, 0)
  service.Check()
  const first = service.pending
  service.Check()
  assert.equal(sends, 1)
  service.Reset()
  service.Enabled = () => true
  service.OnAttach()
  service.Finish(first, '7.0.0')
  assert.equal(service.status, 'AAJ-UI-320')
  service.Finish(service.pending, '1.1.0')
  service.OnAttach()
  assert.equal(sends, 2)
  assert.equal(service.latest, '1.1.0')
  assert.equal(service.phoneVersion, '1.1.0')
  service.Reset()
  service.Enabled = () => false
  service.Check()
  service.Finish(service.pending, '1.1.0')
  assert.equal(service.latest, '1.1.0')
  assert.equal(service.phoneVersion, '')
})

test('the update bulletin waits for the phone and becomes unread once per release and save', () => {
  let facts = new Map(), enabled = true, combat = true, present = true
  let state = 'inactive', visited = true, delivered = 0
  const options = {DoNotNotify: 'silent', Notify: 'notify'}
  const journal = {
    GetEntryByString: (path, kind) => present && path === 'contacts/aaj_updates/releases/bulletin' && kind === 'gameJournalPhoneMessage' && {},
    ChangeEntryState() {}, GetEntryHash: () => 7, GetEntryState: () => state,
    SetEntryVisited: (_, value) => { visited = value },
    ChangeEntryStateByHash(hash, value, notify) {
      assert.equal(hash, 7)
      if (notify === options.Notify) {
        assert.equal(state, 'inactive')
        assert.equal(visited, false)
        delivered++
      }
      state = value
    },
  }
  const env = {IsDefined: Boolean, Equals: (a,b) => a === b, StrReplace: (s,a,b) => s.replaceAll(a,b),
    gameJournalEntryState: {Active: 'active', Inactive: 'inactive'}, JournalNotifyOption: options, ModLog() {},
    GameInstance: {
      GetQuestsSystem: () => ({GetFactStr: k => facts.get(k) ?? 0, SetFactStr: (k,v) => facts.set(k,v)}),
      GetJournalManager: () => journal,
      GetScriptableSystemsContainer: () => ({Get: () => ({IsPhoneEnabled: () => true, IsPhoneAvailable: () => true})}),
    }}
  const service = {Enabled: () => enabled, PostBulletin: method('UpdateCheck', 'PostBulletin', ['journal'], env)}
  const poll = method('UpdateCheck', 'DeliverPhoneNotice', ['player'], env)
    .bind(service, {GetGame: () => ({}), IsInCombat: () => combat})
  service.phoneVersion = '1.1.0'
  poll()
  assert.equal(delivered, 0)
  combat = false
  poll()
  visited = true
  service.phoneVersion = '1.1.0'
  poll()
  assert.equal(visited, true)
  assert.equal(delivered, 1)
  service.phoneVersion = '1.2.0'
  poll()
  assert.equal(delivered, 2)
  facts = new Map()
  enabled = false
  service.phoneVersion = '1.2.0'
  poll()
  assert.equal(delivered, 2)
  enabled = true
  present = false
  service.phoneVersion = '1.2.0'
  poll()
  assert.equal(facts.size, 0)
  present = true
  service.phoneVersion = '1.2.0'
  poll()
  assert.equal(delivered, 3)
})

test('attached save reads live personal flats after early defaults and isolates control overrides', () => {
  let flats = {}
  let facts = new Map()
  const read = (key, fallback) => flats[key] ?? fallback
  const q = {GetFact: key => facts.get(key) ?? 0, SetFact: (key, value) => facts.set(key, value)}
  const env = {TweakDBInterface: {GetInt: read, GetBool: read, GetFloat: read},
    EInputKey: {IK_None: 0, IK_NumStar: 43}, Equals: (a,b) => a === b, NotEquals: (a,b) => a !== b,
    EnumInt: Number}
  const bridge = {config: {finePerStar: 1000, policeControlAI: false}, available: false,
    EnsureSettings() {}, ReadKey: method('SettingsBridge','ReadKey',['q','fact','fallback'],env),
    BindKey: method('SettingsBridge','BindKey',['q','slot','key'],env),
    ForPlayer: method('SettingsBridge','ForPlayer',['q','panel'],env)}
  flats = {'AAJPersonal.finePerStar':375, 'AAJPersonal.secondsPerStar':30, 'AAJPersonal.custodyEnabled':true,
    'AAJPersonal.policeControlAI':true}
  const c = bridge.ForPlayer(q, false)
  assert.deepEqual([c.finePerStar,c.secondsPerStar,c.custodyEnabled,c.policeControlAI,c.surrenderKey], [375,30,true,true,43])
  assert.equal(bridge.BindKey(q, 2, 43), false)
  assert.equal(bridge.BindKey(q, 1, 27), true)
  facts.set('arrest_jail_v1_prefPoliceControl', 1)
  bridge.ForPlayer(q, false)
  assert.deepEqual([c.surrenderKey,c.policeControlAI], [27,false])
  const old = facts
  facts = new Map()
  bridge.ForPlayer(q, false)
  assert.deepEqual([c.surrenderKey,c.policeControlAI], [43,true])
  facts = old
  assert.equal(bridge.BindKey(q, 1, 0), true)
  bridge.ForPlayer(q, false)
  assert.equal(c.surrenderKey, 0)
  c.finePerStar = 710
  bridge.ForPlayer(q, true)
  bridge.available = true
  bridge.ForPlayer(q, false)
  assert.equal(c.finePerStar, 710)
})

test('capturing a key never dispatches the action being rebound', () => {
  const saved = [], dispatched = []
  const settings = {CommandForKey: () => 1, BindKey(q, slot, key) { saved.push([slot,key]); return true }}
  const env = {NotEquals: (a,b) => a !== b, Equals: (a,b) => a === b, IsDefined: Boolean, IsNameValid: Boolean,
    EInputKey: {IK_Escape: 'esc', IK_Backspace: 'back', IK_None: 'none'}, EInputAction: {IACT_Press: 'press'},
    GameInstance: {GetScriptableServiceContainer: () => ({GetService: () => settings}), GetQuestsSystem: () => ({})}}
  const session = {bindingSlot: 1, CurrentSession: () => 3, player: {GetGame: () => ({})},
    Unavailable: () => '', Notice() {}, Execute(action) { dispatched.push(action) },
    OnKey: method('Session','OnKey',['event'],env)}
  const press = (key, action = 'press') => session.OnKey({GetKey: () => key, GetAction: () => action})
  press('K','release'); press('K')
  assert.deepEqual(saved, [[1,'K']]); assert.deepEqual(dispatched, [])
  press('K')
  assert.deepEqual(dispatched, ['surrender'])
  session.bindingSlot = 2; press('esc')
  session.bindingSlot = 2; press('back')
  assert.deepEqual(saved, [[1,'K'],[2,'none']])
  assert.deepEqual(dispatched, ['surrender'])
})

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
    runtime: {config:{itemsReady:true}, Command(command) { if (command === 'surrender') {log.push(command); return true} return false }, SyncRestrictions() {}},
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
  assert.deepEqual(log.splice(0), ['surrender', 'AAJ-UI-068'])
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
  const player = {...f.player, IsAttached: () => true, IsDeadNoStatPool: () => flags.dead, IsReplacer: () => flags.replacer,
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

test('bounty recognition uses each eligible officer’s native detection progress', () => {
  const player = {GetGame() {}, GetWorldPosition: () => 0, GetEntityID: () => 1}
  const makeOfficer = (affiliation = 'NCPD', type = 'human') => {
    const sense = {visible: true, progress: 0, policies: [],
      IsAgentVisible() { return this.visible }, GetDetection() { return this.progress },
      ReevaluateDetectionOverwrite() { this.policies.push(shouldDetect.call(this, player)) }}
    const officer = {distance: 10, GetWorldPosition() { return this.distance }, IsQuest: () => false,
      GetRecord: () => ({Affiliation: () => ({Type: () => affiliation})}), GetSenses: () => sense,
      IsAttached: () => true, GetNPCType: () => type, IsDeadNoStatPool: () => false, IsIncapacitated: () => false}
    sense.GetOwner = () => officer
    return officer
  }
  const candidates = [makeOfficer(), makeOfficer(), makeOfficer('Civilian'), makeOfficer('NCPD','drone')]
  const [first, second] = candidates
  const env = {IsDefined: Boolean, Equals: (a,b) => a === b, NotEquals: (a,b) => a !== b,
    gamedataAffiliation: {NCPD:'NCPD'}, gamedataNPCType: {Human:'human'}, ArraySize: a => a.length,
    ArrayPush: (a,b) => a.push(b), ArrayErase: (a,i) => a.splice(i,1), ArrayContains: (a,b) => a.includes(b),
    MaxF: Math.max, AAJPoliceAI: {Candidates: () => candidates}, VehicleComponent: {IsMountedToVehicle: () => false},
    ScriptedPuppet: {IsPlayerCompanion: () => false}, Vector4: {Distance: (a,b) => Math.abs(a-b)}}
  const shouldDetect = method('BountyDetection','ShouldStartDetectingPlayer',['player'], {...env, wrappedMethod: () => false})
  const changed = method('BountyDetection','OnPlayerDetectionChangedEvent',['evt'], {...env, wrappedMethod: () => true})
  const bounty = {officers: [], scanDelay: 0}
  for (const [name,args] of Object.entries({Eligible:['officer','player'], Forget:['index','player'],
    Clear:['player'], Update:['player','atLarge','dt']})) bounty[name] = method('BountyDetection',name,args,env)
  const tick = (atLarge = true) => bounty.Update(player,atLarge,.25)

  assert.equal(tick(),false)
  assert.deepEqual(bounty.officers,[first,second])
  assert.deepEqual(first.GetSenses().policies,[true])
  for (const officer of [first,second]) {
    officer.GetSenses().progress = 65
    assert.equal(changed.call(officer,{newDetectionValue:65}),true)
  }
  assert.equal(tick(),false)
  first.GetSenses().visible = false
  first.GetSenses().progress = 0
  assert.equal(tick(),false)
  second.distance = 16
  assert.equal(tick(),false)
  assert.deepEqual(second.GetSenses().policies,[true,false])
  changed.call(second,{newDetectionValue:100})
  assert.equal(tick(),false)
  first.GetSenses().visible = true
  changed.call(first,{newDetectionValue:100})
  assert.equal(tick(false),true) // Vanilla raised heat before the next AAJ poll.
  bounty.Clear(player)
  assert.equal(first.aajBountyIdentified,false)
  assert.deepEqual(first.GetSenses().policies,[true,false])
  assert.equal(tick(false),false)
  first.GetSenses().progress = 100
  tick()
  assert.equal(tick(),true)
})

test('only full detection resumes one saved three- or five-star pursuit after evasion', () => {
  for (const openCase of [1,3]) {
    let caseID=openCase, heat=0, locked=true, full=false, queries=0, clears=0
    const target=openCase+2, requests=[], notices=[]
    const q={GetFact: key => key.endsWith('_phase') ? 0 : caseID, SetFact: (_,n) => {caseID=n}}
    const prevention={IsSystemEnabled:()=>true,IsSystemLocked:()=>locked,IsChasingPlayer:()=>false,
      GetHeatStageAsInt:()=>heat,QueueRequest:r=>requests.push(r.heatStage)}
    const player={GetPreventionSystem:()=>prevention,GetGame() {}}
    const env={IsDefined:Boolean, MaxF:Math.max, GameInstance:{GetQuestsSystem:()=>q}, PreventionConsoleInstructionRequest:class {},
      AAJBountyDetection:class {Update(){queries++;return full} Clear(){clears++}},
      EPreventionSystemInstruction:{Active:1}, EPreventionHeatStage:{Heat_3:3,Heat_5:5}}
    const runtime={player,Heat:()=>heat,Quests:()=>q,Notice:k=>notices.push(k),
      ClearBountyDetection:method('SentenceRuntime','ClearBountyDetection',[],env),
      confinement:{heatRetry:0,Pursue:method('Confinement','Pursue',['player','dt'],env)}}
    const run=method('SentenceRuntime','PollFugitive',['s','dt'],env).bind(runtime)
    const tick=()=>run({escapeCase:caseID},.25)
    tick(); assert.equal(queries,0)
    locked=false; heat=1; tick(); assert.equal(queries,0)
    heat=0; tick(); tick(); assert.equal(caseID,openCase)
    assert.deepEqual(requests,[]); assert.deepEqual(notices,[])
    full=true; heat=1; tick(); assert.equal(caseID,openCase+1)
    assert.deepEqual(requests,[target]); assert.deepEqual(notices,['AAJ-UI-328'])
    assert.equal(clears,1)
    tick(); assert.deepEqual(requests,[target])
    heat=target; tick(); tick(); assert.equal(caseID,openCase)
    assert.deepEqual(requests,[target]); assert.equal(notices.length,1)
  }
})

for (const route of ['police', 'immediate return', 'legacy return after evasion', 'failed transfer and retry']) {
  test(`native poll carries ${route} across reloads through checkout`, () => exerciseRecapture(route))
}

function exerciseRecapture(route) {
  const f = fixture(9000, 100)
  const notices = [], q = f.q
  q.SetFactStr = q.SetFact
  let heat = 1, now = 1000, held = false, returns = 0, stores = 0, advances = 0, open = false
  let position = {X: 10, Y: 5, Z: 0}
  function Vector4(X,Y,Z,W) { Object.assign(this,{X,Y,Z,W}) }
  Vector4.Distance = (a,b) => Math.hypot(a.X-b.X,a.Y-b.Y,a.Z-b.Z)
  const env = {...f.env, Vector4, MaxF: Math.max, AbsF: Math.abs, FloorF: Math.floor,
    RoundF: Math.round, CosF: Math.cos, SinF: Math.sin, Deg2Rad: n => n*Math.PI/180,
    NotEquals: (a,b) => a !== b, ArrayPush: (a,b) => a.push(b), ArrayContains: (a,b) => a.includes(b),
    GetLocalizedTextByKey: k => k, IntToString: String, StrReplace: (s,a,b) => s.replaceAll(a,b),
    GameTime: {GetSeconds:n=>n}, AAJSession: {Get:()=>({OnCustodyAudit(){}})},
    AAJDebtPayment: {CommitBooking:(player,free)=>f.commit(free)},
    AAJLegacySleep: {Cleanup:()=>true}, AAJBountyDetection: class {Update(){return false} Clear(){}},
  }
  const bind = (obj,file,names) => {
    for (const [name,args] of Object.entries(names)) obj[name]=method(file,name,args.split(',').filter(Boolean),env,
      obj === env.AAJSentenceSnapshot ? 'AAJSentenceSnapshot' : undefined)
    return obj
  }
  env.AAJSavedPosition = class {}
  bind(env.AAJSavedPosition,'SentenceSnapshot',{Read:'quests,prefix',Write:'quests,prefix,point',Valid:'point',InBounds:'value'})
  env.AAJSentenceSnapshot = class {}
  bind(env.AAJSentenceSnapshot,'SentenceSnapshot',{Read:'quests',Clear:'quests',SetRemaining:'quests,remaining'})
  bind(env.AAJSentenceSnapshot.prototype,'SentenceSnapshot',{Stage:'quests',Save:'quests',Book:'player,free'})
  env.AAJCellLayout = {}
  bind(env.AAJCellLayout,'FacilityRuntime',{Here:'player',Point:'x,y,z,yaw',Origin:'id',Vector:'p',Offset:'origin,x,y,yaw',
    Jail:'origin,severe',Place:'s',Distance:'player,point',Same:'a,b',Approach:''})
  env.AAJCellLayout.Below = () => false
  env.AAJOffenderProfile = class {constructor(){this.fineScale=this.sentenceScale=1}}
  env.AAJAdmissionPolicy = {}
  bind(env.AAJAdmissionPolicy,'AdmissionPolicy',{Default:'rank',Resolve:'config,heat,escapeCase,free,state',Restorable:'s'})
  env.AAJConfinement = class {}
  bind(env.AAJConfinement,'Confinement',{RecaptureRank:'escapeCase,stars',CrossedExit:'origin,before,after,boundary'})
  bind(env.AAJConfinement.prototype,'Confinement',{PauseObservation:'',Observe:'player,radius,doorOpen,boundary',
    ReturnedToCell:'quests,position',Pursue:'player,dt'})
  env.AAJArrestTransfer = class {constructor(){this.facilityWait=this.clearRequests=this.clearRetry=this.arrivalWait=0}}
  bind(env.AAJArrestTransfer.prototype,'ArrestTransfer',{RecordClear:'',Pursuit:'heat,acceptedHeat,free,dt,elapsed,timeout',Entry:'ready,fixedWorld,staged,canStage,dt',
    Arrival:'arrived,dt,timeout',EntryExpired:'staged,timeout'})
  let teleports = 0
  Object.assign(env.AAJArrestTransfer,{TeleportSaved:(p,point)=>{position=env.AAJCellLayout.Vector(point);teleports++},
    ClearPursuit:()=>{heat=0}})
  bind(env.AAJArrestTransfer,'ArrestTransfer',{Enter:'player',ReturnToOrigin:'player'})
  env.AAJBookingArrival = class {Observe(){const seen=this.seen; this.seen=true;return !!seen}}
  env.AAJOwnedSleep = {Active:()=>false}
  env.AAJSentenceClock = class {constructor(){this.fraction=0}}
  bind(env.AAJSentenceClock,'SentenceClock',{AdvanceTo:'time,target',SettleCheckout:'quests,time',ServeRest:'quests,time,target'})
  bind(env.AAJSentenceClock.prototype,'SentenceClock',{Tick:'quests,time,dt'})
  env.AAJSentenceCheckout = {}
  bind(env.AAJSentenceCheckout,'SentenceCheckout',{Begin:'quests,emergency,ready,gateAccessible',ConfirmArrival:'quests,distance,doorOpen',
    PrepareRecovery:'quests,player,custody',ReturnProperty:'player,custody',Settle:'quests,time,player,custody'})
  const player={...f.player,GetWorldPosition:()=>position,GetWorldYaw:()=>54,
    GetPreventionSystem:()=>({GetHeatStageAsInt:()=>heat,IsSystemEnabled:()=>true,IsSystemLocked:()=>false,IsChasingPlayer:()=>false})}
  env.AAJCustodySystem = {PersonalCuffPolicy: method('Custody','PersonalCuffPolicy',['q'],env)}
  const custody={UncuffPersonalGear:()=>true,Pending:()=>held,Store(){held=true;stores++;return 1},Phase:()=>3,RecoverLegacyReturn:()=>false,
    WarningCount:()=>0,HotkeyWarningCount:()=>0,
    GearPending:()=>false,StartGearReturn:()=>true,EndRecaptureAttempt(){},BeginReturn(){},Return(){if(held){held=false;returns++}return 1}}
  const time={GetGameTime:()=>now,SetGameTimeBySeconds(n){now=n;advances++}}
  const config={severeArrestEnabled:true,finePerStar:1000,secondsPerStar:60,gameHoursPerStar:6,cellRadius:8,transferTimeout:12,policeTimeout:12}
  const pref={selected:1}
  config.custodyEnabled=true
  env.AAJSentenceRuntime={Number:s=>s}
  function attach() {
    const r={player,config,pref,custody,clock:new env.AAJSentenceClock(),confinement:new env.AAJConfinement(),elapsed:0,
      Quests:()=>q,Time:()=>time,Heat:()=>heat,Notice(key){if(key) notices.push(key)},Text:text=>notices.push(text),
      arrest:{CanTransfer:()=>true},PoliceUpdate(){},PollKnockdown(){},SyncRestrictions(){},sleep:{Update:()=>''},
      facility:{ready:true,Open:()=>open,EntryReady:()=>true,owner:{UnlockForCheckout:()=>true},
        Update(p,s){this.id=s.facilityId;this.origin=s.roomOrigin},UpdateVisit(){}},
      Pause(){this.confinement.PauseObservation()}}
    return bind(r,'SentenceRuntime',{Command:'command',Accept:'reason',ClearHeat:'',Poll:'allowed,dt',
      ClearBountyDetection:'',PollFugitive:'s,dt',Accepted:'s,dt',Cancel:'s,returnOrigin',Book:'s',Serving:'s,dt',StartRelease:'s,emergency,resume',Checkout:'s,dt',
      NotifyCellExit:'',Property:'result,requested'})
  }
  const phase = () => q.GetFact('arrest_jail_v1_phase')
  let r=attach()
  const poll = (dt=.25) => r.Poll(true,dt)
  const book = () => {
    poll();poll()
    assert.equal(q.GetFact('arrest_jail_v1_transferEntered'),1)
    const count=teleports
    r=attach()
    const store=custody.Store
    custody.Store=()=>0
    const noticeCount=notices.length
    poll();poll()
    assert.equal(phase(),3)
    assert.equal(notices.length,noticeCount)
    custody.Store=store
    poll()
    assert.equal(teleports,count)
    assert.equal(phase(),1)
  }
  assert.equal(r.Accept('knockdown'),'')
  book()
  assert.deepEqual(notices,['AAJ-UI-072'])
  assert.deepEqual(f.totals(),[8000,100,1])
  r.Poll(false,120)
  assert.equal(q.GetFact('arrest_jail_v1_remaining'),60)
  // Two close, live samples cross the ordinary exit in its rotated local frame.
  const origin=env.AAJSavedPosition.Read(q,'arrest_jail_v1_roomOrigin')
  const localY = y => env.AAJCellLayout.Vector(env.AAJCellLayout.Offset(origin,0,y,180))
  f.set('breached',1);open=true
  position=localY(-3.6);poll();position=localY(-2.3);poll()
  assert.equal(phase(),1)
  position=localY(-3.95);poll()
  assert.equal(phase(),0);assert.equal(q.GetFact('arrest_jail_v1_escapeCase'),2)
  if (route === 'police') {
    heat=1
    assert.equal(r.Accept('knockdown'),'')
  } else {
    heat=3
    if (route === 'legacy return after evasion') {
      f.set('escapeRoom_valid',0)
      r=attach();position=localY(-2);poll()
      assert.equal(phase(),0)
      assert.equal(q.GetFact('arrest_jail_v1_escapeCase'),1)
      heat=0;position=localY(-3.9);poll()
      r.Poll(false,2);position=localY(-2);poll()
      assert.equal(phase(),0)
      position=localY(-3.1);poll()
    }
    position=localY(-2.4);poll()
    assert.equal(phase(),3)
    assert.equal(q.GetFact('arrest_jail_v1_stars'),3)
    if (route === 'failed transfer and retry') {
      r.facility.EntryReady=()=>false
      poll(15)
      assert.equal(phase(),0);assert.equal(held,true);assert.equal(returns,0)
      assert.deepEqual(f.totals(),[8000,100,1])
      assert.equal(q.GetFact('arrest_jail_v1_escapeCase'),2)
      heat=3;r=attach();poll();assert.equal(phase(),0)
      position=localY(-3.2);poll();position=localY(-2.4);poll()
      assert.equal(phase(),3)
    }
  }
  open=false
  assert.equal(q.GetFact('arrest_jail_v1_facilityId'),2)
  notices.length=0
  book()
  assert.deepEqual(notices,['AAJ-UI-281'])
  assert.equal(q.GetFact('arrest_jail_v1_blindfolded'),1)
  assert.deepEqual(f.totals(),[5000,100,2]);assert.equal(stores,2)
  r=attach()
  notices.length=0
  if (route === 'police') {
    r.sleep.Update=()=>{
      assert.ok(env.AAJSentenceClock.ServeRest(q,time,q.GetFact('arrest_jail_v1_releaseTime')))
      r.sleep.Update=()=>''
      return 'settled'
    }
    poll()
  } else { poll(180) }
  assert.equal(advances,1);assert.equal(phase(),1)
  open=true;poll()
  assert.equal(phase(),2)
  poll(15);poll()
  assert.deepEqual(notices,['AAJ-UI-084'])
  position=env.AAJCellLayout.Vector(env.AAJSavedPosition.Read(q,'arrest_jail_v1_exit'))
  // Save between confirmed walk-out and the inventory burst. Resume elsewhere.
  assert.equal(env.AAJSentenceCheckout.ConfirmArrival(q,0,true),true)
  position={X:2,Y:8,Z:3};const beforeReturn=teleports
  r=attach();poll()
  const returnItems=custody.Return
  custody.Return=()=>0
  poll()
  assert.deepEqual(notices,['AAJ-UI-084'])
  custody.Return=returnItems
  poll();poll()
  assert.deepEqual(notices,['AAJ-UI-084','AAJ-UI-094'])
  assert.equal(phase(),0);assert.equal(teleports,beforeReturn)
  assert.equal(returns,1);assert.equal(advances,1);assert.deepEqual(f.totals(),[5000,100,2])
  open=false;pref.selected=2
  notices.length=0
  r.Command('admitFree');book()
  assert.deepEqual(notices,['AAJ-UI-330'])
  assert.equal(q.GetFact('arrest_jail_v1_fine'),0)
  r.Command('emergency');poll()
  assert.equal(phase(),0);assert.equal(returns,2);assert.equal(advances,1)
  assert.deepEqual(f.totals(),[5000,100,2])
}

test('a cancelled session callback cannot tick or schedule work against the next save', () => {
  const log=[]
  const session={callback:{},CurrentSession:()=>2,Unavailable:()=>'',lastTick:9.75,
    updates:{DeliverPhoneNotice(){log.push('phone')}},
    runtime:{Poll(allowed,dt){log.push([allowed,dt])}},Schedule(){log.push('schedule')}}
  const poll=method('Session','Poll',['poll'],{MaxF:Math.max,IsNameValid:Boolean,
    EngineTime:{ToFloat:Number},GameInstance:{GetEngineTime:()=>10},GetGameInstance:()=>({})})
  poll.call(session,{})
  assert.deepEqual(log,[])
  const current=session.callback
  poll.call(session,current);poll.call(session,current)
  assert.deepEqual(log,['phone',[true,.25],'schedule'])
})
