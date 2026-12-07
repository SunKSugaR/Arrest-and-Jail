# Migrating AAJ gameplay to redscript

Use the Nexus 0.10.2 release as the compatibility baseline. Move gameplay into redscript and keep Codeware, TweakXL, ArchiveXL and RED4ext as dependencies. Players can keep CET installed for other mods. Make each phase independently testable and choose the release version and date at packaging time.

## Migration phases

### 0. Establish the baseline

Keep separate copies of 0.10.2 saves from before arrest, during a sentence and while property is awaiting return. Record the player's balance, debt, and the equipment slot and attachments of one stored item. Use the inputs and expected results from the Lua tests as migration examples.

From a fresh game process, repeat the surrender-to-release sequence with the same save and settings. Record any existing issues for comparison.

### 1. Move item and restriction records to TweakXL

Move record registration from `handcuff_item.lua` and `restrictions.lua` using the approach in `HandcuffSlots.reds`. Preserve item, status effect and slot IDs, the optional EquipmentEx slot and the way AAJ merges vendor stock. Remove the corresponding Lua registrations and initialization retries in the same change. Lua continues to handle arrests during this phase.

On an existing save, equip and unlock the original cuffs. Check that general stores and junk shops stock keys after restocking and retain their existing inventory. Test equipping cuffs with and without EquipmentEx and verify that restrictions applied by other mods still work.

### 2. Move session handling and player input

Create a redscript entry point for each game session. Observe player attachment and detachment, menus, save loading and scheduled callbacks before handing over commands one at a time. With both CET and Mod Settings absent, verify that players can find and use surrender, debt payment, emergency release and the player actions previously available only through the overlay.

Load the same save twice and confirm that one keypress invokes one action. Press a bound key during loading and in a menu, then resume gameplay and check for a delayed action. Switch characters and verify the new character's balance, debt and sentence.

### 3. Move the full sentence lifecycle

Move decisions and game operations from `core.lua`, `profiles.lua` and `game.lua` into redscript, reusing the existing police, custody and interaction scripts. Include prison device management from `prison.lua`, sleep acknowledgements, escape and recapture, and the updates that drive police, restrictions and custody. Read-only decisions can move incrementally. Disable the corresponding Lua updates and retries in the same change that hands over each operation.

Complete a one- or two-star ordinary sentence, then test three- or four-star confinement and recapture after escape. Verify that the fine is charged only after arrival and door locking. Load a serving save, wake from sleep, use emergency release and retry a property return. Check for duplicate charges, repeated time advances and duplicate items.

### 4. Remove the runtime Lua dependency

Check access to settings, key bindings, facility visits, direct admission, emergency cuff removal, property-return retries, bilingual prompts and diagnostics. Rehearse an upgrade with existing `settings.json`, `prison.json` and `locations.json` files. Verify that the new implementation can read them, or provide a separate conversion tool if needed. Update packaging, validation and installation instructions, and check for a leftover Lua entry point after upgrading.

In a separate test profile without CET, upgrade from 0.10.2 and complete the full gameplay loop. In the regular mod collection with CET installed, verify that only one copy of AAJ handles each action. Check the release ZIP contents and documented dependencies against both results.

## Save compatibility and rollback

Preserve the `arrest_jail_v1_` quest facts, custody ledger, original ItemIDs, facility identifiers, scene paths and manual cuff flag. Loading a serving save must restore the rules and location captured at admission. At each stage, give one implementation sole responsibility for each money change, item transfer, time advance and device spawn. On load, cancel old callbacks before restoring the current save's state.

Keep the existing Lua tests as a behavioral reference and check the new implementation against the same examples. To roll back a test, restore the previous phase's package together with a copy of the save made before testing.

## Testing in a mod collection

- Compile offline, deploy after normal game exit and test from a fresh process in the current setup. An optional in-game command to reapply AAJ settings could update options for future admissions while preserving the current sentence snapshot. Loading edited `.reds` files requires a separate script compilation and reload mechanism.
- Start each phase with an in-game check specific to its change. For session and sentence changes, load a serving save, switch to a pre-arrest save, then reload the serving save. Final checks cover property and equipment return, beds and doors, control after waking, escape and recapture. Exercise both old and new saves and record offline compilation separately.
- If loading crashes again, record the time, save, preceding action and whether this was the first load after launch. Keep the matching crash report and redscript and RED4ext logs. Compare 0.10.2 and the migrated build using the same collection and save copies. If the crash is repeatable, narrow it down in a separate profile containing only the required dependencies.

See the [testing guide](TESTING.md) for existing scenarios and the [development guide](DEVELOPMENT.md) for builds, backups and deployment.
