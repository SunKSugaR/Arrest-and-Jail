# Testing and verification limits

Current version: **1.0.0**. This is a regression guide for future changes and bug reproduction.

## Gameplay test record

On 2026-12-10 the player confirmed that the blindfold re-equip and character preview retest passed on the deployed 1.0.0 build.

On 2026-12-09 the player confirmed that zero range blacked out the view. The camera override leaked distant scenery at 0.5 m, the mesh produced glare, and the collision mosaic turned a pedestrian into a blocky blob.

The player also reported a brief blackout followed by normal street vision with the screen particle build. The session trace recorded the AAJ blindfold in the Face and Eyes slots during normal gameplay. The HUD cover was hidden as soon as the effect handle became valid.

On 2026-12-10 the player saw complete darkness with the cold-blue camera feed. Eight trace entries reported deepnet_view. This confirms atlas selection and camera activation only.

A second session showed darkness while the near view recorded 22 to 551 submitted strokes per sample. A later build moved contacts to the notifications layer before the spherical mask was restored.

Later on 2026-12-10 the player tested the depth_based_sobel edge-line material on the camera shell. The scene stayed normal most of the time and only flickered to black when jumping, at some camera angles or in third person. No lines appeared. The material was retired in favour of the world-space LiDAR point view.

The first LiDAR build drew points only after a Tab press, and the points then turned with the camera. The chained DelayCallbackNextFrame loop ran once per sensing start. The view now uses a per-frame TickOnEvent on the player. While it runs, lidarFrames in the restriction trace must keep increasing.

The player then reported that people and cars appeared as balls. The rays had included the AI collision group, whose capsules stand in for bodies. The rays now leave out that group and add Vehicle. People within range are sampled from their Head, Chest, Hips, LegLeft, LegRight, RightHand and LeftHand slots (slots a rig lacks are skipped), with a line-of-sight ray so walls still hide them. Whether LeftHand exists and whether the Vehicle group gives car hulls is not verified in game. The draw loop now skips points whose camera view and sample are unchanged and refreshes fade and size in four staggered groups.

In the next test the player measured about 10 FPS lost while standing still with points in range, and more while moving. Cars looked right. People were recognisable only as a column. The memory is now 1200 points, and sensing and drawing alternate frames, so each runs every second frame. Limbs are now elliptic tubes oriented to the person, with shoulders, hips and a mirrored left arm when the rig has no LeftHand slot. Ray hits are classified with Codeware's TraceResult.GetHitEntity into world, person (ScriptedPuppet), vehicle (VehicleObject) and interactable (Device, loot container, loot object or item) colours. The player confirmed the colours. Drawing on alternate frames was then reverted: points are drawn every frame again, and only sensing runs on every third frame (24 rays and two people per sensing frame).

On 2026-12-10 the player reported a broad bright arc at specific camera angles with the two-layer sphere. For the revised material, use the same position and light source. Rotate slowly through the angle shown in the screenshot, then put a nearby object in front of the bright area. Check that the background stays black while the object's shape and far-edge blur remain visible. Repeat with the player's usual ray tracing and postprocessing settings. The cooked material check covers depth and color blending. Lens effects applied later in the frame require this in-game comparison.

For the LiDAR view, stand still at the default four metres for a few seconds, then walk past a pedestrian, a door frame and a staircase and turn on the spot. Expect a black screen where light points gather on surfaces within range. The points must stay attached to the world while V moves or turns, with near points shifting faster than far ones. Report if points slide with the camera, sit offset from where surfaces should be, appear only in part of the screen, look too large or small, or never appear. Walk out of a room and look back: the room should remain as fading points until new points replace them. Check that pedestrians form human-shaped figures (head, torso, both arms and legs), that a person behind a wall produces no points, and whether their old positions linger after they move. Check whether cars show their body shape or are missing. Check that people are red, cars amber, and doors, terminals, vending machines, containers and dropped items green, with everything else pale blue. Report the frame rate standing still and while turning. Watch for invisible-wall or trigger-volume points in open air. Compare first and third person, and report any frame-rate drop with the frame rate before and after equipping the blindfold. Repeat at 0.5 m and 10 m. At zero range and while scanning expect blackout. Open inventory, load a save, and remove the visor. Check normal focus and the wardrobe view after removal. The active range reports lidar_view in the restriction trace.

On 2026-12-09 the player reported normal behavior after restarting the game with the global update setting and revised bulletin installed. Hot reload alone was inconclusive in that mod collection.

On 2026-12-09 the player confirmed that walking back into the ordinary cell after a jailbreak led to confinement on 1.0.0. At admission the player saw a restriction warning. The trace showed all four combat effects active and cuffs equipped, with the blindfold appearing in the outfit eye attachment about half a second later. Retest the warning fix on a fresh recapture with EquipmentEx active. Check the blindfold on V and in the wardrobe, the scanner blackout, and the cuff pose.

On 2026-12-08 the player reported completing the major gameplay checks for the phase 4 upgrade. The player then confirmed that switching between Simplified Chinese and English passed in the CET-free 1.0.0-preview.4 test profile with Mod Settings installed. This closed phase 4 acceptance.

On 2026-12-06, the developer confirmed in game on 0.10.0-preview.3 that the scanner offered the ordinary cell door quickhack, V escaped, and police caught V again and returned V to jail.

On 2026-12-06, the developer reported in-game testing through 0.9.17, including arrest/jail, property return, cuffs and menu previews, vendors and keys, dropped-key pickup, clothing/cyberware restrictions, and ripperdoc removal. The developer performs the project's in-game testing.

Known current annex issues are NPC wall clipping and visual inconsistencies from mixed assets. These remain release limitations rather than unfinished acceptance labels for every feature.

For future sessions, record game/dependency versions, installation method, related mods, character/save, steps, expected/actual result, and diagnostics. Compilation, resource validation, and deployment are separate from the developer's gameplay test record.

## Phase 4 upgrade acceptance

The accepted upgrade used copies of the three personal JSON files, a 0.10.2 baseline, no CET loader and optional Mod Settings. The local `build/phase4-upgrade.json` records the original JSON hashes, 62 verified runtime files, 37 imported values and the player’s confirmation. `backups/phase4-accepted-preview4/` retains the local configuration and diagnostics. The test game copy was retired after acceptance.

To reproduce the upgrade, use a separate installation and manual save slot. Install 0.10.2, copy the personal JSON and capture its hashes. Install Mod Settings, upgrade AAJ, run the importer twice and compare the source JSON hashes and installed files with the ZIP. Start a fresh process from that installation.

1. Load a free-play save. Check Pause → Arrest and Jail, visit and return, change facilities, save and reload. Export diagnostics in Recovery. With RedFileSystem, read `r6/storages/ArrestAndJail/diagnostics.txt` for the selected facility, configured fine and sentence, imported coordinates and custody state.
2. Press a key at the title screen before loading. Compare the imported and effective fine in diagnostics. Open Pause → Mod Settings → Arrest and Jail. Verify the imported fine, custody, sentence duration and severe arrest switches. Change a value, select Apply, export again and restore it. Rebind surrender, restart and check the displayed binding. Enable police warning and melee control, then take a real melee hit from an eligible officer during a one- or two-star pursuit after the warning. Export immediately and check melee hits, knockdown requests, actual knockdown entries and arrest status.
3. Enter without a fine. Check the door and floor, then emergency release and remove cuffs. Compare balance and debt before and after. Surrender at one or two stars, check one charge at booking, then save and reload while serving. Use the bed, wake, leave and check the clock and the original stored items. Retry property return twice.
4. With severe arrest enabled, test confinement at three or four stars. Escape an ordinary sentence, get caught again and verify the correct cell, restraints and eventual return. Switch between pre-arrest and serving save copies and check for duplicate debits, items or time advances.
5. Check English and Chinese notices. In the regular CET collection, dispatch one native key and one panel action. Record one charge or state transition for each intended action.

The numbered steps are the regression procedure. The recorded player confirmation covers the major gameplay checks and language switching in the CET-free profile. For a future change to the optional CET panel, check one key press and one panel action in the regular CET collection and record the observed result separately.

## Targeted gameplay follow-up

- Check manually from Recovery in each AAJ menu with RedHttpClient and RedData installed. With automatic checks off, verify the result appears only in Recovery. With either plugin absent, verify the dependency hint and normal gameplay.
- On first use, confirm **Automatically check for updates (all saves)** is on. Turn it off in save B, load the earlier save A without saving B, switch characters, then quit normally and relaunch. Each should show the switch off. Turn it on again and repeat.
- With a newer stable Nexus main file, close Recovery and return to free roam. Read the **AAJ · Updates** bulletin in English and Simplified Chinese. Check the full mod name and opt-out instructions against both menus. Once read and saved, another check for the same release should leave the bulletin read. A later stable release should mark it unread again. Switch saves during a request and verify each inbox retains its own history. A preview, current version, or failed request should produce no text.
- To preview the phone UI before a newer public release exists, load a disposable save in free roam with CET. Paste the following into its console once, close the overlay, then check V’s messages. Reload the original save afterward. This activates the journal entries directly and tests their presentation independently of the network check.

  ```lua
  local j = Game.GetJournalManager()
  local contact = "contacts/aaj_updates"
  local active = gameJournalEntryState.Active
  j:ChangeEntryState(contact, "gameJournalContact", active, gameJournalNotifyOption.DoNotNotify)
  j:ChangeEntryState(contact .. "/releases", "gameJournalPhoneConversation", active, gameJournalNotifyOption.DoNotNotify)
  j:ChangeEntryState(contact .. "/releases/bulletin", "gameJournalPhoneMessage", active, gameJournalNotifyOption.Notify)
  ```

- In the regular CET collection, open the preview.4 panel, switch between its pages and dispatch a key action and a panel action on a save copy. Check for one state change or debit per input. The CET-free acceptance run exercised the pause menu.
- The rare fall on distant no-fine admission has an automated rollback case. If it recurs in game, record the approach, return position, balance and debt. The annex wall-clipping and cuffed phone/smoking animation issues are tracked separately from the phase 4 upgrade.

## Offline checks

```powershell
python tools/test.py
python -m unittest discover -s tests -p test_deploy.py
python -m unittest discover -s tests -p test_cell_navigation.py
```

Lua tests check syntax and mocked contracts. Deployment tests must use temporary fake game directories, covering backup, rollback, hardlinks, hot deployment, local edits, and personal data. Navigation tests check geometry/contracts, not live NPC behaviour.

For changed scripts/resources, use [Development](DEVELOPMENT.md). Keep reports tied to source/archive hashes. `python tools/deploy.py --dry-run` is read-only live inspection; rejection while AAJ is Vortex-managed is expected.

## Installation and facilities

- One AAJ version installed. With CET, check the panel version and startup log. Without CET, check the native pause entry and redscript startup log. Personal data and other mods preserved.
- Visit/test both cells from nearby and a distant district. For free entry, confirm the exterior loads first on a distant approach. The floor at the saved destination must support the player across consecutive polls before transfer and the player must settle before admission commits. On a fall through the entry or exterior, check the return to origin and unchanged balance and debt. Check floor, furniture, lighting, parking, and doorway clearance.
- Both wall-query counts reach 5 before entry. Timeout returns to origin without fine or property loss.
- Observe actual police paths along walls/doorways, distinguishing movement, animation displacement, and spawning inside. Record unit type and `fixedWorld`/`wallNPC`/`wallPlayer`.
- Switching after leaving the current devices creates no competing beds or missing floor. Old-location sentences finish before safe migration.

- Buy cuffs and keys at a refreshed general or junk vendor. Drop and retrieve loose cuffs, including a pair from a previous version. Check normal and emergency checkout with multiple pairs, a stored personal pair, and a save/load mid-return. Load a preview.5 save stopped at restraint collection. Confirm that the existing ledger returns the deposited belongings, loose and worn jail cuffs are collected, and a subsequent reload preserves the returned inventory.
- In free play, open the CET Restraints tab and wear the blindfold twice. Verify the face and wardrobe previews, scanner blackout and normal movement. Save/load, remove it twice, and check previous face and outfit gear, cuff state and the custody ledger. Verify that the panel cannot remove a required recapture blindfold.
- With cuffs off, equip the issued blindfold and remove it directly in inventory. Check the open inventory model immediately, reopen inventory and wardrobe, then save and reload. The model should show bare eyes or the outfit eyewear worn before the blindfold, and scanning should work. Repeat by swapping directly to glasses. With EquipmentEx, try an empty eye slot, an outfit with eyewear, and eyewear manually changed in the wardrobe while the issued mask was on. Check that the chosen outfit piece survives and that the unequipped mask remains in the backpack.
- After taking the blindfold off in the character panel, equip that same item from EquipmentEx with the Face slot empty. Check the inventory puppet immediately, reopen the wardrobe and reload a save. The eye slot should retain the blindfold. Take it off in the wardrobe, put it back on from the character panel, then repeat from the backpack. Check the open preview and the previously worn glasses after each change. Repeat the inventory checks without EquipmentEx.
- In both supported languages, inspect the names and descriptions of the cuffs, key and blindfold in the backpack. Equip the cuffs from the backpack and from the EquipmentEx right-wrist slot. Check the rings and pose in both previews, then unlock them with the key and verify the rings disappear. The key should have a backpack action and no wearable slot.
- Load a free-play save with an empty Face slot and an AAJ-applied blindfold still present in the active EquipmentEx outfit. Without equipping anything, check third person and the inventory preview. Repeat using the panel removal after the issued item has already been returned. Verify that both models clear, existing glasses and other outfit pieces survive, and the blindfold stays off after saving to a new slot and reloading. The restrictions trace in `arrest-debug.json` includes the Face equipment record, both physical eye attachments and whether the outfit owns the eye slot.
- Wear face gear and an EquipmentEx eye-slot appearance before recapture. Save/load in confinement and during release. Check both previews during confinement, and verify the original face gear and outfit appearance after release.

## Arrests and sentences

On 2026-12-09, the player reported that fugitive recognition and handcuff retention after a confinement escape passed multiple rounds of in-game testing on the 1.0.0 build.

- Escape the ordinary cell, lose all three stars outside, and save. Approach a patrol on foot from behind cover. Step into view within 15 metres and watch the native detection indicator. Break sight partway through, wait for suspicion to subside, then return to view until one officer fully detects V. Expect a single AAJ notice and three stars only after full detection. Repeat with two officers and after reloading the fugitive save. Check a civilian, a drone and a pre-escape save as controls.
- Escape confinement with the cuffs equipped. Check the wrists and weapon restriction immediately outside, after losing five stars, and after reloading that save. Unlock the cuffs with a key or visit a ripperdoc, save and reload, and check that they stay off. Repeat the crossing with cuffs already removed. Full detection should still restore five stars in both cases. Use emergency recovery and revisit the patrol at zero stars to confirm the case is closed and the issued gear has been collected.

- With ordinary property storage enabled, deposit an identifiable item. Hack the ordinary door during an eligible sentence. Step outside the door and back before reaching the exterior escape line. The ordinary sentence should continue. Cross the escape line, turn around at three stars and enter the same cell. Expect one transfer to confinement, a blindfold and one fine after the confinement door locks.
- Repeat from an open escape case after losing heat. Pick up a second item, save outside and reload. Standing still or approaching only the corridor should leave the case open. Walk through the original door and finish confinement. Verify that both items return once and that reloading checkout preserves the balance and inventory. On a pre-escape save, walking through that door should have no recapture effect.

On 2026-12-07 the tester reported that the in-game retest passed on the 0.10.2 refactor build deployed at 18:17. The three reported issues were Lizzie's Extended Reality UI opening on admission, combat restrictions after loading a serving save, and a checkout warning for three outfit preview items.

- With Lizzie's Braindances installed, carry its Extended Reality chip and braindance cartridges and enable property custody. On an ordinary direct admission, verify both stack counts stay constant and the Extended Reality UI stays closed. At checkout, compare the counts again. The custody audit should list both items under `braindance_access_item`.
- With outfit previews active, check that preview ItemIDs encountered at admission are listed under `preview_instance`. Real unequipped clothing remains eligible for custody. Load an older serving save that already holds preview instances and verify checkout returns the originals. A preview-only attribute difference remains visible in the per-item audit. A real item's attribute difference or any attachment mismatch should still raise a warning.
- In an ordinary cell without cuffs, enable **Restrict combat while serving** in Mod Settings. Verify drawing a weapon and using fists are blocked before and after loading the same serving save. Export the AAJ trace and check `configuredCombat=true`, `scope=true` and `effectsReady=true` after attachment. Repeat with the setting off and check that combat is available on both sides of the load.

- Direct three-/four-star admission with no escape history. With cuffs and combat restriction on, confirm the scanner quotes 6 RAM on the confinement door, denies 5 RAM (also with Overclock), and debits 6 once on success. Repeat without a cyberdeck. Check unrelated targets and ordinary-door pricing.
- Walk through the open confinement exit before expiry. Expect five stars, retained property and no lower-tier booking after heat decays or a reload. Emergency release recovers the ledger once. Check that remaining inside or sleeping gives normal release.
- Escape ordinary custody and get caught. Check that confinement applies a blindfold even with both restriction settings off. Use the default four-metre range and check the bed, door, walls and loose furniture. In free play repeat on a street with parked cars and NPCs. Move across the range boundary, change the setting to zero, half a metre and ten metres while wearing the mask, and check visibility after removing it. Check distant visibility and the centred warning over solid black. Hold the scanner for at least ten seconds and pan across targets. Release and confirm the near view returns. Repeat with toggle mode, and with a rebound scan control. Open the pause menu while holding scan, release inside the menu, then resume and check that the blackout clears when focus is off. Aim at a fresh device or NPC long enough to scan it. Attempt to tag it, change targets, pulse and submit a quickhack using both the scanner list and a shortcut. Check after removing the mask that the target is still unscanned and untagged, RAM is unchanged and the door stayed locked. Repeat by putting on the mask over an open scanner with a selected hack. Verify scanning and uploading work again with the mask removed. Compare the issued blindfold with Items.Visor_02_basic_01 in inventory and wardrobe. Test an existing issued blindfold after restarting and loading a save. Verify the native bed skips time, and the door allows normal release. Check loading the serving save, emergency release, a pre-arrest save and player detach for lingering shade, highlights or scan locks.

- Test the scanner with a cyberdeck equipped and quickhacks available. Scan the same ordinary door before admission, during an eligible sentence, and after release. Confirm that the native remote door action appears during the sentence, also after reloading a serving save. Repeat with a non-deck OS. If the action is missing, export support logs while serving and inspect the `escapeDoor` section of `police-audit.json`.

- On a fresh save confirm the ordinary door has no escape hack. Enable confinement and finish one normal confinement sentence. With a cyberdeck and quickhacks available, hack the ordinary door. Stay inside, sleep or let time expire and verify normal release. Repeat and walk past the exterior corridor before expiry. Expect three stars and no property return.
- Compare locked/open police approaches to the two fixed rooms and watch for units spawning inside. Save/load before opening, after opening, during pursuit, after losing stars, and during recapture. Re-arrest at one star and verify confinement with the original and newly acquired property, including two batches of the same stackable item. Check normal release, emergency recovery and loading a pre-escape save.

- One-/two-star surrender works with a visible valid officer; obstructed, out-of-range, dead, unconscious, and non-police targets are rejected.
- Three-/four-star admission requires confinement enabled and ready. Missing facilities do not charge or downgrade. Five stars remain vanilla.
- Test real knockdowns, vehicle impacts, late-arriving officers, and multiple officers. Wait for safe recovery; distinguish stagger, crouch, falling, and death.
- Optional warning/melee behaviour works for tested unit types; acceptance stops participating officers attacking without changing unrelated NPCs.
- Charge only after admission. Test full/insufficient balance, debt, partial repayment, and no automatic future collection.
- With 1,500 outstanding and 700 on hand, use the payment key. Expect 700 paid, 800 outstanding and zero cash. With 1,000 on hand, pay the remainder from the CET panel. Expect 200 cash and zero debt. Press again and check that cash stays at 200. Reload the pre-payment save and check its original balances. Try payment during admission, then try the key with the panel open. Check for a single HUD notice per accepted request.
- Menus/loading/scenes block or pause appropriate actions without replaying keys. Settings affect the next sentence.
- Complete naturally and through sleep; approach both bed sides, repeat, test male/female V, wake-up landing, and walk-out release. No double time advancement.
- Abort sleep without settling time; emergency-release after control returns, preserving paid fines/debt and completing property return.
- Save/load during confinement/release, then load a pre-arrest save and another character without leaking state.

## Property and restrictions

- Ordinary storage on/off and mandatory confinement storage follow policy. Quest items, installed cyberware, and equipped non-weapons stay protected.
- Compare original upgraded/iconic/modded items, attachments, effective stats, stacks, grenades/healing items, equipment, and quick slots before/after.
- Save/load during store/held/return/equip stages. Missing containers preserve pending return, and retry does not duplicate.
- Normal/emergency release and disabling storage retain return obligations. Never clear a ledger/container to resolve a mismatch.
- Combat restriction and police suppression work independently, preserving movement, camera, scanning, sleep/door interactions, and other mods' effects.
- Release, leaving the area, disabling options, free-save loading, and CET interruption leave no stale AAJ effects; later crimes can trigger pursuit.

## Handcuffs and release interface

On 2026-12-08, the player confirmed that the deployed 0.10.2 refactor build started successfully and that the phone and smoking animations played normally with cuffs off. With cuffs on, the player reported that both actions could still start and that the first-person smoking motion visibly conflicted with the cuff pose. Cuffed action handling remains open for the refactor.

- Cold-start with the regular mod collection and reach the main menu. Load an uncuffed, on-foot, out-of-combat save and check other first-person animations (for example, a phone call or lighting a cigarette). Equip cuffs and verify the live behind-the-back pose, wrist rings and hinge. Unlock, repeat the other animations, then load a serving save and a free save. Check the inventory preview separately. Record the game and mod versions with the results.

- Acquire/equip through inventory, CET, and EquipmentEx; one visible set, synchronized wardrobe state.
- No-key unlock rejected; test success, failed unlock/key drop, pickup, retry, and failed wardrobe-removal restoration.
- Confirm general/junk vendor types, existing-save restocks, and €$250 price.
- Start an ordinary sentence wearing personal cuffs and carrying several keys. Test with property storage on and off, normal and emergency release, and a save/load during checkout. Check the original cuff and key quantities, an empty wrist slot in EquipmentEx, and free hands after another reload. Repeat with an inactive outfit and with EquipmentEx absent. Confinement still confiscates keys without a return-ledger entry. Unlocking does not release or immediately reapply sentence cuffs.
- Ripperdoc removal charges €$500 correctly; test insufficient funds/cancellation, retained cuffs, and allowed cyberware installation/removal.
- Check weapons, arm cyberware, Sandevistan, Berserk, optical camo, Blood Pump, and Kerenzikov. Existing effects can end; unrelated restrictions survive cleanup.
- Lock vanilla torso/outfits, EquipmentEx upper-body layers/custom slots, including equipment from stash/wardrobe storage. Permitted lower-body/head/accessory slots work.
- Load a differently clothed save after EquipmentEx restores it; no old torso snapshot or lost clothing.
- Check live/preview poses, icons, hidden preview weapons, walking/running/turning/crouching, male/female V, bodies, thick clothing, and clipping.
- With female V standing still in the same jacket, compare rear views before cuffing, while cuffed, and after unlocking. Keep the camera position and zoom fixed. Check the shoulder seams in the world and wardrobe, then turn and walk to check that each ring follows its wrist.
- Watch the hinge from behind and from the side through a full cuffed idle loop, walking, and turns. The steel bridge should keep its shape and the right ring should fold at the pin without a gap. Repeat in the inventory preview and check that suspending and resuming the pose hides and restores the bridge.
- Sleep suspends/restores pose; manual wear saves correctly; release clears sentence restraints. Emergency cuff removal recovers without ending the sentence.

## Session commands and fine settlement

Run `node --test tests/player_commands.test.cjs` from the project root for the isolated command and wallet checks. The harness executes the decision bodies with mock engine services and synthetic quest facts. It covers an 80,000 balance, full and partial payment, rejected debits, transfer guards, free admission, duplicate commits, menu selection invalidation, restraint records and owned-sleep recovery. Run `python tools/test.py` for CET menu, preference and diagnostic checks and for native confinement, facility, restriction and sleep contracts.

With the AAJ CET module loaded, check Cell status in the overlay and verify the pause list has no AAJ entry. With the panel unavailable, open Pause > Arrest and Jail, check the physical status of both cells, browse the restraint and recovery pages and return to gameplay. Browsing is sufficient to check labels, navigation and cancellation. A paid transaction is unnecessary for this check. Offline tests do not exercise the game's Ink navigation or callback timing.

## Localization and optional dependencies

- Compile with/without EquipmentEx and with/without Mod Settings. Without EquipmentEx, inventory wear/unlock and AAJ's own cuff slot remain available.
- Switch game text language between English and Chinese. Check CET, Mod Settings, Native Settings UI, notices, bed actions, inventory/wardrobe hints, descriptions, and ripperdoc dialog. Other supported languages use English.
- Keep formatted values and localization placeholders intact. Missing engine text uses the game text-language setting for Chinese/English recovery controls. Named-key regression tests model ArchiveXL's FNV aliases rather than looking up a string-keyed dictionary directly.
- The CET panel shows player actions and concise status; raw slot dumps, resource/vendor counts, and internal diagnostic panels stay out of the release menu. Support exports remain available.

## Removal and reporting

- End sleep, release, remove cuffs, return all property, and save outside before uninstalling.
- Preserve affected saves, diagnostic exports, relevant CET/redscript/ArchiveXL logs, and deployment receipts/backups for failures. Avoid posting private data publicly.
