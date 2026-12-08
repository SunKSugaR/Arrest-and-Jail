# Migrating AAJ gameplay to redscript

The migration used Nexus 0.10.2 as its save and personal-configuration baseline. In 1.0.0-preview.4, redscript owns core gameplay. Codeware, TweakXL, ArchiveXL and RED4ext remain required. CET supplies an optional interface, JSON configuration adapter and extended diagnostics.

## Accepted implementation (2026-12-08)

Phase 3 is complete on `codex/pure-redscript-refactor`. The player accepted the native gameplay loop in the local 1.0.0-preview.1 build at `fd6ec32`. On preview.2 the player launched the CET-free upgrade and exported diagnostics. The selected severe cell and imported coordinates appeared, but the active fine was 1000 instead of 375 and the sentence length was 60 instead of 30. The player also reported missing key configuration and no apparent police melee knockdown. Preview.3 reads personal settings on player attachment, adds save-local controls and exposes hit and knockdown diagnostics. AAJ runs with defaults. The CET-free preview.4 acceptance profile includes optional Mod Settings to exercise gameplay configuration and key bindings. The upgrade importer seeds missing AAJ menu settings from personal JSON. The player subsequently reported completing the major gameplay checks. The player confirmed the final Simplified Chinese and English switching check on preview.4. Phase 4 acceptance is complete.

| Area | Current ownership |
|---|---|
| Records and equipment (phase 1) | TweakXL and redscript register the restraints, vendor stock and prison effects. CET checks record readiness at startup. Custody now protects braindance access items and outfit previews. |
| Session, input and menus (phase 2) | Redscript tracks the attached player and dispatches commands from key bindings, the CET panel and the native pause menu. Keep the CET settings/debug panel as the preferred interface when present. The native menu provides the fallback. Both display cell status. |
| Money and sentences (phase 3) | Redscript owns sentence snapshots, transfer decisions and teleports, fine payments, the serving countdown, bed-scene acknowledgements, world-time settlement, release intent, walk-out confirmation and property checkout. The attached native session polls facility readiness and drives admission, release and restriction updates. Redscript observes confinement and escape, requests the initial pursuit and selects the recapture rank. |
| CET independence (phase 4) | Without CET, the standalone importer seeds Mod Settings gameplay options and TweakXL facility preferences. The native menu exports diagnostics. CET retains its panel and existing personal file adapter. The optional overlay can continue to call the shared native commands. |

**Verification to carry forward.** The player confirmed the checkout build at `c8fa9ab` passed in game. The player also tested the confinement, escape and recapture build at `1d7585d` in game and reported no issues. The player reported successful in-game retests of the custody/restriction fixes and session/key dispatch. On the affected legacy save, selecting **Remove blindfold** once after loading cleared the stale preview and third-person appearance. The previous build at `dcbd7dc` passed the automated suite, offline script compilation and deployment verification for 48 files. The rare free-admission fall has an automated rollback case. The rare fall and the latest CET panel layout were tracked separately from the CET-free acceptance run.

### Phase 3 implementation and integrated test

`AAJSentenceSnapshot` reads and writes the 0.10.2 quest facts. The CET adapter passes signed integer thousandths for coordinates and yaw, preserving the original rounding across the RTTI boundary. Phase 0 reads only phase, escape case and gear recovery. Phases 3, 1 and 2 restore the accepted arrest, serving sentence and checkout respectively. `AAJSentenceRuntime` interprets the restored state and `AAJAdmissionPolicy` validates accepted arrests. Booking stages the snapshot and calls the native wallet commit synchronously. Other snapshot saves publish the phase last.

The adapter suite loads synthetic 0.10.2 facts for a staged free transfer and an interrupted checkout, switches saves and reloads each twice. It exercises the shipped snapshot method bodies with fake quest services. Live save compatibility and CET marshalling still need a game session.

1. On save copies, record the balance, debt, clock and one stored item's attachments. Load a staged free transfer twice and check the arrest origin and eventual landing. Reload a checkout twice and verify the same release target, clock, balance, debt and original item.
2. Test ordinary and severe fixed-world bookings from a distant district. An unstreamed floor, missing wall, or missing, open or unlocked door must keep phase 3 active until arrival succeeds or the transfer rolls back. Verify that a free admission leaves balance and debt intact.
3. On copies of a serving save, test natural expiry and wake-up from the tagged bed. Reload before and after wake settlement and check the clock and remaining sentence. Abort an owned scene and confirm the unserved time survives.

`AAJArrestTransfer` issues police-clear requests, stages the player at the exterior, enters the cell and returns to the saved arrest origin on failure. It tracks the readiness observations and timeouts for one attempt. Each teleport intent is saved before the request. A phase-3 save with `transferStaged = 1` resumes at the exterior, while `transferEntered = 1` resumes landing and lock checks without teleporting again. Older saves read zero for the new fact. The native session dispatches those checks before custody storage and booking.

`AAJSentenceClock` persists whole seconds of eligible gameplay. Reloading resets the fractional second. Natural expiry in a cell, successful rest and ordinary checkout all use the saved absolute release time. Emergency checkout leaves the clock alone. `AAJSleepMonitor` observes Tier4 during the owned bed scene, waits for landing, checks the attached player and sentence target, then serves the remaining time and acknowledges the scene. An interrupted acknowledgement can retry at the same target. The native poll runs sleep observations through Tier4 and retires the legacy sleep lab.

`AAJSentenceCheckout` persists the destination and emergency flag before opening the door or teleporting. An ordinary cell checkout confirms arrival within 0.9 m of the exit, with an open door for native cells. Other checkouts use 2 m. Once arrival is saved, a reload can resume anywhere. After the native restriction update observes arrival, redscript captures issued gear, settles the clock and processes at most one burst from the original-item ledger per poll. An unavailable bridge, failed return or unfinished gear capture keeps phase 2 active. Manual property retry clears the ledger error and the next checkout poll resumes it. Phase 0 continues to retry any previously captured gear removal.

`AAJConfinement` checks the live outward crossing before enforcing the cell radius. A load, gameplay pause, unavailable cell or corrective teleport discards the previous sample. The native observer writes pending case 2 for an ordinary escape or 4 for a severe escape, then closes the serving phase. It requests three or five stars respectively and acknowledges the case once the game reports the target. Losing heat after acknowledgement leaves the case open. Ordinary recapture selects the severe profile at a minimum rank of three. A severe escape awaits special admission. Booking closes the case only after successful payment or free admission. The native facility runtime samples the live door and resolves the saved layout.

`AAJFacilityDevices` restores tagged doors and beds at the saved placement, including rotated legacy cells. It creates the legacy dynamic shell when the sentence uses one. Fixed-world shells stay under world streaming. The system checks all tagged IDs before changing facilities, keeps one matching entity per tag and waits for retired entities to detach before spawning replacements. Legacy sleep-lab cleanup uses the same removal queue. Attached devices receive initialization requests until their native controllers report ready and the sleep scene resolves the correct bed. The player confirmed in game that the facility devices spawned and responded to interaction on build `e2a2f7e`.

The facility owner reads the saved sentence to close and lock the door during admission and confinement. Expiry, checkout or a recorded breach requests an unlock. The player opens the unlocked door through the existing interaction. The native poll retries an unconfirmed request after one second and reapplies the policy when it reacquires a door. The active fixed-world door offers the escape quickhack only during an eligible sentence. The ordinary facility also requires completed confinement and a configured, registered severe recapture destination. The native admission policy checks the severe successor profile.

`AAJSentenceRestrictions` reads the live sentence and manual restraint state, then applies or releases the existing native watchdog. A confirmed walk-out or emergency release ends the sentence restrictions before equipment restoration. `AAJSentenceCheckout` owns recovery eligibility, manual retry and the original-item return burst. `AAJPoliceEncounter` drives the existing police AI service from live heat, the accepted phase and configured destination availability. The attached native session schedules these operations. CET can record their outcomes.

The player confirmed the restriction, police and property-recovery handoff on build `519b032` in game. The next gameplay test covers the complete lifecycle in one build.

**Integrated handoff.** A Codeware session-ready event starts one delay callback. Session end and script reload cancel it. Each player attachment gets fresh transfer, checkout, escape and sleep observers. Menu transitions reset the elapsed-time sample and discard the previous doorway observation. The CET panel and the fallback pause menu submit commands to the same session. CET reload alone does not restart a sentence.

**In-game acceptance, 2026-12-08.** The player reported that both requested playthroughs passed on `fd6ec32`. The ordinary sentence covered surrender, a single fine after the cell door locked, and walking out after serving the sentence. The escape playthrough covered recapture into severe confinement, saving and loading during the sentence, and checkout with the balance and stored equipment checked.

## Migration phases and historical handoffs

The following entries record the implementation and acceptance criteria at each phase. The ownership table above describes preview.4.

### 0. Establish the baseline

Keep separate copies of 0.10.2 saves from before arrest, during a sentence and while property is awaiting return. Record the player's balance, debt, and the equipment slot and attachments of one stored item. Use the inputs and expected results from the Lua tests as migration examples.

From a fresh game process, repeat the surrender-to-release sequence with the same save and settings. Record any existing issues for comparison.

### 1. Move item and restriction records to TweakXL

Move record registration from `handcuff_item.lua` and `restrictions.lua` using the approach in `HandcuffSlots.reds`. Preserve item, status effect and slot IDs, the optional EquipmentEx slot and the way AAJ merges vendor stock. Remove the corresponding Lua registrations and initialization retries in the same change. Lua continues to handle arrests during this phase.

On an existing save, equip and unlock the original cuffs. Check that general stores and junk shops stock keys after restocking and retain their existing inventory. Test equipping cuffs with and without EquipmentEx and verify that restrictions applied by other mods still work.

**Development branch progress.** `RestrictionRecords.reds` registers the five existing transient prison effects. TweakXL imports the cuffs, key, blindfold, icons, prices, vendor items and private attachment slot from `r6/tweaks/ArrestAndJail/items.yaml`. `HandcuffSlots.reds` adds the private slot to player templates. `ItemRecords.reds` links the optional wrist and eye slots and appends missing AAJ stock entries to market and junk vendors.

**Item handoff acceptance.** Start a fresh process with an existing save. Check cuff and key names, icons and prices, equip the original cuffs, unlock with a key and try the blindfold. Restock a general store and a junk shop and check for one listing of each item alongside existing merchandise. With EquipmentEx, check wrist and eye placement. Without it, verify the private cuff slot, native visor placement and empty key placement. The offline database check covers vanilla flat names, types, record references and the shipped item contract. Vendor restocking and wardrobe behavior require a game session.

**Runtime comparison pending.** Use the three save copies described in phase 0. On the first fresh launch, inspect the five AAJ effects and their vanilla sources. Enable prison combat restrictions, load the serving save, then release with an independently applied restriction still active. Check that AAJ effects disappear, the independent effect survives and the door quickhack remains available when the player is eligible. Repeat after loading the pre-arrest save in the same process.

**Legacy blindfold recovery, tested in game.** Loading the affected save still showed the blindfold. Selecting **Remove blindfold** once in the CET custody panel cleared it, and the player reported that subsequent checks passed. Automatic cleanup on load remains unverified for this save.

### 2. Move session handling and player input

Create a redscript entry point for each game session. Observe player attachment and detachment, menus, save loading and scheduled callbacks before handing over commands one at a time. With both CET and Mod Settings absent, verify that players can find and use surrender, debt payment, emergency release and the player actions previously available only through the overlay.

Load the same save twice and confirm that one keypress invokes one action. Press a bound key during loading and in a menu, then resume gameplay and check for a delayed action. Switch characters and verify the new character's balance, debt and sentence.

**Session and key dispatch.** The player reported that the in-game session and binding retest passed on commit `f0d4f7e`. `Session.reds` listens for Codeware session boundaries, checks the attached controlled player and assigns each attachment a transient generation. A single key listener dispatches each unambiguous press with that generation. CET discards pending work when the session changes.

**Manual debt payment.** The configured key and both AAJ interfaces call the same native session command. `DebtPayment.reds` reads the loaded save’s debt and deducts up to the available balance. A rejected deduction leaves the debt intact. Phases 3 (accepted arrest) and 2 (release) protect transfers across loads. The pause menu shows the outstanding amount before selection.

**Pause menu and command ownership.** The CET panel is the preferred frontend. Each pause-list rebuild asks the loaded panel whether it is available. Without a response, Pause > Arrest and Jail supplies the fallback controls. This presentation choice is independent of gameplay ownership. The menu and the CET panel share the same session dispatcher for payment, surrender, emergency recovery, all seven restraint actions, facility selection, visits, free admissions, property retries, legacy releases, support export and initialization retry. The pause list uses the game's keyboard, controller and pointer navigation. Browsing sends no gameplay command. Selecting an action resumes play and makes one attempt against the original attachment. A new pause menu, save switch or detach invalidates the selection. Regular key presses in menus are discarded.

**Phase 2 controller responsibilities.** At the phase 2 handoff, redscript handled the wallet, restraint requests and owned-sleep abort. Lua still drove restrictions, arrest, transfer, checkout, property recovery and diagnostic exports. Phase 3 transferred the gameplay operations to redscript. Phase 4 added native settings import and support exports for CET-free play.

**Restraint query for integrations.** Call `AAJHandcuffEquipment.IsEquipped(player)` on the attached player before starting an action that requires free hands. This public read-only redscript method checks for AAJ's cuff item in its attachment slot. It covers manual and sentence cuffs, including while the pose is suspended. An equip request or a prison combat restriction alone leaves the result false.

The owner of an action that needs free hands checks the query before starting the action, including spawning props or consuming items. Apply this rule to AAJ's own actions where appropriate. Other mods can opt in directly or through a separate optional compatibility patch. Keep the player's loaded animation graph available to other mods. Test an integrated action before cuffing, while cuffed, and after unlocking. A request made while cuffed should have no side effects and should require a fresh input after unlocking.

As each native gameplay owner stabilizes, document the states it can expose and the requests it can safely accept. The [integration API roadmap](ROADMAP.md#integration-api-for-other-mods) covers optional status-effect tags, query availability and command outcomes.

### 3. Move the full sentence lifecycle

Move decisions and game operations from `core.lua`, `profiles.lua` and `game.lua` into redscript, reusing the existing police, custody and interaction scripts. Include prison device management from `prison.lua`, sleep acknowledgements, escape and recapture, and the updates that drive police, restrictions and custody. Read-only decisions can move incrementally. Disable the corresponding Lua updates and retries in the same change that hands over each operation.

Complete a one- or two-star ordinary sentence, then test three- or four-star confinement and recapture after escape. Verify that the fine is charged only after arrival and door locking. Load a serving save, wake from sleep, use emergency release and retry a property return. Check for duplicate charges, repeated time advances and duplicate items.

**Booking fines.** After the existing custody, arrival and door-lock checks, the native snapshot stages the sentence fields while phase 3 still marks the accepted arrest. Redscript deducts the affordable amount, adds the unpaid balance to existing debt, records the payment and commits phase 1 synchronously. Failure to stage the fields precedes all wallet changes. A rejected debit leaves the wallet and debt intact. A repeated commit sees phase 1 and exits. Free admission skips both the wallet and debt. The native session now schedules the transitions and observes the facility.

**Arrival and door confirmation.** The native session selects and prepares the saved facility. Redscript samples the floor and both sets of five walls at fixed-world entry and booking. Booking requires the player within two metres and the tagged door's live controller to report closed and locked. A fixed-world landing needs two consecutive successful observations on the same door. A lost facility, failed observation or restored arrest starts the count again. Legacy dynamic cells use one arrival observation with the door check. Point-only bookings use the destination distance. Walk-out requires an open, unlocked door with ready logic.

### 4. Remove the gameplay dependency on Lua

Check access to settings, key bindings, facility visits, direct admission, emergency cuff removal, property-return retries, bilingual prompts and diagnostics. Rehearse an upgrade with existing `settings.json`, `prison.json` and `locations.json` files. Verify that the new implementation can read them, or provide a separate conversion tool if needed. Update packaging, validation and installation instructions, and check for a leftover Lua entry point after upgrading.

In a separate test profile without CET, upgrade from 0.10.2 and complete the full gameplay loop. In the regular mod collection with CET installed, verify that only one copy of AAJ handles each action. Check the release ZIP contents and documented dependencies against both results.

## Save compatibility and rollback

Preserve the `arrest_jail_v1_` quest facts, custody ledger, original ItemIDs, facility identifiers, scene paths and manual cuff flag. Loading a serving save must restore the rules and location captured at admission. At each stage, give one implementation sole responsibility for each money change, item transfer, time advance and device spawn. On load, cancel old callbacks before restoring the current save's state.

Keep the existing Lua tests as a behavioral reference and check the new implementation against the same examples. To roll back a test, restore the previous phase's package together with a copy of the save made before testing.

## Historical design decisions

| Handoff | Implementation at the time | Proposed boundary and acceptance check |
|---|---|---|
| Session and input (phase 2) | The pause menu, CET panel and configured bindings dispatch through the native session. Accepted arrest, return from a visit and release checkout reach the existing controller. | Exercise the native session with the optional panel unloaded. Run the full loop without CET once those owners move. |
| Save format and sentence settlement (phase 3) | The native snapshot owns quest-fact persistence and native fine settlement commits the admission phase. CET converts between Lua world coordinates and integer thousandths. The native custody system owns the original-item ledger. | Verify interrupted checkout and a save switch during transfer in game. Preserve the snapshot and original ItemIDs as the transition owners move. |
| Facilities and sleep (phase 3) | The native facility runtime supplies placement and schedules facility checks. Redscript owns tagged devices and checks arrival, doors and sleep completion. | The native facility owner applies the sentence lock and escape quickhack policy. Exercise an unstreamed cell, a failed door lock and a reload between wake-up and settlement. |
| Settings and recovery UI (phases 2–4) | `settings.lua`, `prison.lua` and `game.lua` read three personal JSON files. The native pause menu exposes recovery and export commands. Lua still reads the personal files and writes diagnostic exports. | Keep the existing menu command names when replacing each controller operation. Define the native settings source before retiring the Lua reader. Prototype importing all three files against copies, including malformed data. Keep the current sentence snapshot authoritative. Test facility visits, cuff removal and pending property return in a CET-free profile, in both supported languages. |

## Testing in a mod collection

- Run `python tools/build_and_deploy.py` for gameplay updates. After a hot deployment, reload changed scripts with RedHotTools and changed Lua with CET **Reload all mods**. Use a fresh process when comparing startup behavior or testing a different dependency profile.
- Start each phase with an in-game check specific to its change. For session and sentence changes, load a serving save, switch to a pre-arrest save, then reload the serving save. Final checks cover property and equipment return, beds and doors, control after waking, escape and recapture. Exercise both old and new saves and record offline compilation separately.
- If loading crashes again, record the time, save, preceding action and whether this was the first load after launch. Keep the matching crash report and redscript and RED4ext logs. Compare 0.10.2 and the migrated build using the same collection and save copies. If the crash is repeatable, narrow it down in a separate profile containing only the required dependencies.

See the [testing guide](TESTING.md) for existing scenarios and the [development guide](DEVELOPMENT.md) for builds, backups and deployment.
