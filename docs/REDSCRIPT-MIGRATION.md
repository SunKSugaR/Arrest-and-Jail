# Migrating AAJ gameplay to redscript

Use the Nexus 0.10.2 release as the compatibility baseline. Move gameplay into redscript and keep Codeware, TweakXL, ArchiveXL and RED4ext as dependencies. Players can keep CET installed for other mods. Make each phase independently testable and choose the release version and date at packaging time.

## Migration phases

### 0. Establish the baseline

Keep separate copies of 0.10.2 saves from before arrest, during a sentence and while property is awaiting return. Record the player's balance, debt, and the equipment slot and attachments of one stored item. Use the inputs and expected results from the Lua tests as migration examples.

From a fresh game process, repeat the surrender-to-release sequence with the same save and settings. Record any existing issues for comparison.

### 1. Move item and restriction records to TweakXL

Move record registration from `handcuff_item.lua` and `restrictions.lua` using the approach in `HandcuffSlots.reds`. Preserve item, status effect and slot IDs, the optional EquipmentEx slot and the way AAJ merges vendor stock. Remove the corresponding Lua registrations and initialization retries in the same change. Lua continues to handle arrests during this phase.

On an existing save, equip and unlock the original cuffs. Check that general stores and junk shops stock keys after restocking and retain their existing inventory. Test equipping cuffs with and without EquipmentEx and verify that restrictions applied by other mods still work.

**Development branch progress.** `RestrictionRecords.reds` registers the five existing transient prison effects. TweakXL imports the cuffs, key, blindfold, icons, prices, vendor items and private attachment slot from `r6/tweaks/ArrestAndJail/items.yaml`. `HandcuffSlots.reds` adds the private slot to player templates. `ItemRecords.reds` links the optional wrist and eye slots and appends missing AAJ stock entries to market and junk vendors. CET reads back item readiness at startup and still handles arrests and player actions.

**Item handoff acceptance.** Start a fresh process with an existing save. Check cuff and key names, icons and prices, equip the original cuffs, unlock with a key and try the blindfold. Restock a general store and a junk shop and check for one listing of each item alongside existing merchandise. With EquipmentEx, check wrist and eye placement. Without it, verify the private cuff slot, native visor placement and empty key placement. The offline database check covers vanilla flat names, types, record references and the shipped item contract. Vendor restocking and wardrobe behavior require a game session.

**Runtime comparison pending.** Use the three save copies described in phase 0. On the first fresh launch, inspect the five AAJ effects and their vanilla sources. Enable prison combat restrictions, load the serving save, then release with an independently applied restriction still active. Check that AAJ effects disappear, the independent effect survives and the door quickhack remains available when the player is eligible. Repeat after loading the pre-arrest save in the same process.

**Legacy blindfold recovery, tested in game.** Loading the affected save still showed the blindfold. Selecting **Remove blindfold** once in the CET custody panel cleared it, and the player reported that subsequent checks passed. Automatic cleanup on load remains unverified for this save.

### 2. Move session handling and player input

Create a redscript entry point for each game session. Observe player attachment and detachment, menus, save loading and scheduled callbacks before handing over commands one at a time. With both CET and Mod Settings absent, verify that players can find and use surrender, debt payment, emergency release and the player actions previously available only through the overlay.

Load the same save twice and confirm that one keypress invokes one action. Press a bound key during loading and in a menu, then resume gameplay and check for a delayed action. Switch characters and verify the new character's balance, debt and sentence.

**Session and key dispatch.** The player reported that the in-game session and binding retest passed on commit `f0d4f7e`. `Session.reds` listens for Codeware session boundaries, checks the attached controlled player and assigns each attachment a transient generation. A single key listener dispatches each unambiguous press with that generation. CET discards pending work when the session changes.

**Manual debt payment.** The configured key and the CET panel call the same native session command. `DebtPayment.reds` reads the loaded save's debt and deducts up to the available balance. A rejected deduction leaves the debt intact. Phases 3 (accepted arrest) and 2 (release) protect transfers across loads. While Lua owns the sentence, it also supplies its pending transfer and release-timeout state at the moment of the request. Booking charges, surrender and emergency release still use the Lua controller.

### 3. Move the full sentence lifecycle

Move decisions and game operations from `core.lua`, `profiles.lua` and `game.lua` into redscript, reusing the existing police, custody and interaction scripts. Include prison device management from `prison.lua`, sleep acknowledgements, escape and recapture, and the updates that drive police, restrictions and custody. Read-only decisions can move incrementally. Disable the corresponding Lua updates and retries in the same change that hands over each operation.

Complete a one- or two-star ordinary sentence, then test three- or four-star confinement and recapture after escape. Verify that the fine is charged only after arrival and door locking. Load a serving save, wake from sleep, use emergency release and retry a property return. Check for duplicate charges, repeated time advances and duplicate items.

### 4. Remove the runtime Lua dependency

Check access to settings, key bindings, facility visits, direct admission, emergency cuff removal, property-return retries, bilingual prompts and diagnostics. Rehearse an upgrade with existing `settings.json`, `prison.json` and `locations.json` files. Verify that the new implementation can read them, or provide a separate conversion tool if needed. Update packaging, validation and installation instructions, and check for a leftover Lua entry point after upgrading.

In a separate test profile without CET, upgrade from 0.10.2 and complete the full gameplay loop. In the regular mod collection with CET installed, verify that only one copy of AAJ handles each action. Check the release ZIP contents and documented dependencies against both results.

## Save compatibility and rollback

Preserve the `arrest_jail_v1_` quest facts, custody ledger, original ItemIDs, facility identifiers, scene paths and manual cuff flag. Loading a serving save must restore the rules and location captured at admission. At each stage, give one implementation sole responsibility for each money change, item transfer, time advance and device spawn. On load, cancel old callbacks before restoring the current save's state.

Keep the existing Lua tests as a behavioral reference and check the new implementation against the same examples. To roll back a test, restore the previous phase's package together with a copy of the save made before testing.

## System design decisions for the next handoffs

| Handoff | Current implementation and gap | Proposed boundary and acceptance check |
|---|---|---|
| Session and input (phase 2) | Debt payment has a native entry point. All three default keys are unbound. Surrender snapshots an accepted arrest before clearing heat. Emergency release can abort an owned sleep or resume property return. | Move surrender together with its admission checks and saved snapshot. Route a discoverable in-game action menu through the same session commands. Keep emergency abort available during AAJ sleep. Test a menu press, a save switch and two loads with both optional UIs absent. |
| Save format and sentence settlement (phase 3) | `game.lua` encodes positions in thousandths, validates accepted arrests and writes the phase fact last. `Core:finishBooking` couples custody, cash, debt and rollback. `Custody.reds` already owns the persistent original-item ledger. | Put fact encoding and legacy defaults behind a typed sentence snapshot. Give the sentence controller sole authority to charge, change debt and advance time. Keep custody transfers behind the existing ledger API. Port the failed fact-write, resumed booking and interrupted checkout cases before switching writers. Check exact balance, debt, ItemID, attachments and slot after retry. |
| Facilities and sleep (phase 3) | `prison.lua` selects saved or configured placements, resolves tagged devices and polls collision and door state. `native_sleep.lua` settles scene acknowledgements against the sentence release time. A restored entity ID alone cannot authorize charging or time settlement. | Give one facility owner responsibility for tagged beds, doors and cleanup. Return explicit arrival, wall and door-lock results to booking. Bind sleep completion to the current sentence target and attached player. Exercise an unstreamed cell, a failed door lock and a reload between wake-up and settlement. |
| Settings and recovery UI (phases 2–4) | `settings.lua`, `prison.lua` and `game.lua` read three personal JSON files. Several recovery commands and diagnostic exports live in the CET panel. Native bindings alone cover only surrender, payment and emergency. | Define the native entry point and settings source for every existing player action before retiring its Lua caller. Prototype importing all three files against copies, including malformed data. Keep the current sentence snapshot authoritative. Test facility visits, cuff removal and pending property return in a CET-free profile, in both supported languages. |

## Testing in a mod collection

- Compile offline, deploy after normal game exit and test from a fresh process in the current setup. An optional in-game command to reapply AAJ settings could update options for future admissions while preserving the current sentence snapshot. Loading edited `.reds` files requires a separate script compilation and reload mechanism.
- Start each phase with an in-game check specific to its change. For session and sentence changes, load a serving save, switch to a pre-arrest save, then reload the serving save. Final checks cover property and equipment return, beds and doors, control after waking, escape and recapture. Exercise both old and new saves and record offline compilation separately.
- If loading crashes again, record the time, save, preceding action and whether this was the first load after launch. Keep the matching crash report and redscript and RED4ext logs. Compare 0.10.2 and the migrated build using the same collection and save copies. If the crash is repeatable, narrow it down in a separate profile containing only the required dependencies.

See the [testing guide](TESTING.md) for existing scenarios and the [development guide](DEVELOPMENT.md) for builds, backups and deployment.
