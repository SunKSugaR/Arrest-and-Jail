# Changelog

Current package version: **0.10.2**. This file consolidates the former per-build release notes. Earlier investigations and deployment records remain in Git history. The developer reported on 2026-12-06 that implemented gameplay has passed in-game testing. Historical entries describe how that baseline developed.

## 0.10.2 — Blindfold controls in CET

Open **Custody restraints** to wear or remove the blindfold during free play. The controls use the same face garment, vision and scanner behaviour as confinement. Removing the test blindfold restores the previous face equipment and EquipmentEx eye appearance. Recapture still enforces the sentence blindfold.

## 0.10.1 — Blindfold blackout while holding the scanner

The blindfold keeps the blackout and warning up while the scan control is held or the native scanner is visible, including when its HUD loads late. Releasing hold or toggling the scanner off restores nearby outlines after the scanner closes.

## 0.10.0 — Escape, recapture and blindfolded scanning

Ordinary-cell escape leads to a three-star pursuit and blindfolded confinement on recapture. A direct three- or four-star confinement admission allows a 6 RAM door hack. Checkout resumes stored-property returns independently of restraint collection. While blindfolded, opening the scanner shows the centred warning. Target scanning, tagging, pulses, target switching and quickhack submissions are blocked, including a previously selected command. The scanner controls return when the blindfold is removed.

## 0.10.0-preview.6 — Blindfold object outlines and checkout recovery

Within four metres the blindfold highlights the visible edges of the bed and door. Scanning blacks out the scene and centres the notice in the game's warning colour. On arrival at the release point, personal property returns from the existing ledger while the jail tracks outstanding gear by instance. Loading a save interrupted at restraint collection resumes checkout. In-game verification of this update is pending.

## 0.10.0-preview.5 — Restraint checkout and blindfold vision

Loose cuffs can be bought and dropped. Checkout collects the cuffs in the cell before returning stored belongings. Recapture equips a face garment and restores the prior face item on checkout. The blindfold draws nearby collision contours over black. Scanner input stays enabled and gives a localized blackout notice.

## 0.10.0-preview.4 — Confinement escape and recapture blindfold

Direct confinement admission offers a 6 RAM cyberdeck door hack. An outward crossing opens a five-star escape case, retaining stored property until emergency recovery or a future special-facility admission. Ordinary escape followed by recapture now applies a save-local blindfold with limited sight, nearby bed/door outlines, and a scanner lock. Sleeping and normal release remain available. In-game verification for these additions is pending.

## 0.10.0-preview.3 — Ordinary door scanner interaction

When the locked ordinary door becomes eligible for escape, AAJ exposes its native quickhack, rebuilds its netrunner playstyle and refreshes the scanner. The same transition clears the offer when eligibility ends. Export support logs while looking at the locked door to record its actual scanner state, equipped cyberdeck and quickhack restrictions.

## 0.10.0-preview.2 — CET door and custody compatibility

Fixed a prison update error when CET exposed the two-argument door lock method. Door hacking now shares its eligibility through a save-local quest fact. Property storage also uses its original one-argument call and reads the saved escape case on recapture. Reload the REDscript and CET scripts together when updating a running game.

## 0.10.0-preview.1 — Ordinary escape and recapture

- Complete a normal confinement release on this save and enable three-/four-star admission to expose the ordinary cell door's native quickhack. An early outward crossing of the exterior corridor starts a three-star pursuit.
- The escape case survives lost heat and reloads. A subsequent eligible arrest sends V to confinement. Recapture appends eligible property to the same vault and ledger. Emergency recovery can close a fugitive case and return held property.
- Added AI-contact collision shapes to the five walls of each fixed room. NPC traversal, native scanner interaction and inventory transfers require in-game testing for this preview. The December 6 gameplay report covers 0.9.17.

## 0.9.17 — Localization lookup fix

- Fixed named UI resources using unrelated numeric primary keys. UI rows now use primaryKey=0 so ArchiveXL creates the FNV32 and CName/FNV64 aliases; numeric item text IDs remain compatible.
- Removed invalid manually enumerated language codes. English is the ArchiveXL fallback, with explicit Chinese mappings.
- Added Chinese/English Lua fallback based on the game text language while native resources initialize, and a startup log of native localization availability.
- Preserved original letter case for AAJ-owned notifications. Vanilla and other mods' warning styles remain unchanged.
- Replaced direct dictionary test shims with hashed name resolution, including a reproduction of the broken 0.9.16 resource contract and Chinese-before-English fallback merging.

## 0.9.16 — Bilingual release interface

- Added shared English/Chinese native localization, following the game text language, with English fallback for other languages and unavailable Lua localization.
- Localized CET controls, gameplay notices, Mod Settings, Native Settings UI, bed and inventory interactions, item descriptions, wardrobe messages, and ripperdoc dialogs.
- Simplified the CET menu to player actions, facility controls, settings, and recovery/support. Removed raw slot/inventory fields, internal status dumps, resource/vendor counts, and diagnostic panels. Support exports retain troubleshooting detail.
- Checked the optional EquipmentEx integration with both absent-module compilation and the installed-mod compilation; added a regression for registration without its wrist slot.
- Updated release copy with AI-development and custom-prison disclosures, optional dependency behaviour, and the developer's gameplay test report.
- Known annex issues remain: NPC wall clipping and mixed-asset visual inconsistencies. The vanilla prison building/interior is unchanged; deeper integration is planned.

## 0.9.15 — Wardrobe handcuffs, keys, and restrictions

- Made handcuffs clothing items with an EquipmentEx right-wrist entry. Inventory, AAJ controls, and the wardrobe synchronize wear/unlock state without adding a duplicate cuff model.
- Added a separate preview pose and preloaded animation graph for inventory and wardrobe characters. Cuffed previews hide held weapons. The user confirmed the arms-behind-back pose in both previews.
- Fixed torso snapshots leaking between saves. Capture waits for EquipmentEx to restore clothing, then locks the actual upper-body layers, including slots supplied by other mods.
- Made keys droppable. General stores and junk vendors are configured to sell them for €$250 after restocking. Admission confiscates keys outside the return ledger.
- Added a 50% failed-unlock chance that drops the key nearby for retrieval.
- Restricted upper-body clothing/outfit changes and active combat cyberware while cuffed, retaining ripperdoc equipment changes.
- Added €$500 ripperdoc cuff removal, leaving the cuffs in inventory.
- Replaced cuff/key icons with offline renders of their models.
- Added deployment into a running game with RedHotTools, archive-swap verification, and fallback after normal game exit.

The developer subsequently reported these implemented paths tested on 2026-12-06, including vendors, dropped-key pickup, clothing/cyberware restrictions, and ripperdoc removal.

## 0.9.8–0.9.14 — Pose and attachment refinements

Refined wrist attachments, the hinge, elbow direction, standing pose, and running behaviour. Isolated clavicles from running arm swing and limited upper-arm axial twist to reduce shoulder collapse and clothing holes.

For 0.9.14, the user reported a more relaxed pose and much smaller shoulder clipping, with a small acceptable remainder, then reported a complete cuff-flow test without problems.

## 0.9.3–0.9.7 — Inventory cuffs and key unlocking

Added cuff/key acquisition, manual wear saved with the character, key unlocking, and emergency removal. Added native inventory actions/icons, corrected item-record types and inventory visibility, and fixed custom-slot initialization and asynchronous loading. Unlocking a sentence's cuffs prevents immediate reapplication without ending the sentence.

## 0.9.0–0.9.2 — Confinement restraints

Introduced automatic cuffs for new confinement sentences, weapon restrictions, sleep-pose suspension, and release cleanup. Early rigid/root-mounted and IK pose attempts failed in game and were replaced by the later equipment/animation approach. These versions are development history, not recommended alternatives to the current build.

## 0.8.1 — Arrival and initialization

Changed cross-city arrival to approach the prison exterior before testing physical walls and entering the cell. World-anchor availability alone did not prove distant collision readiness. Timeout recovery returns without a fine. Improved fixed-facility initialization while preserving older sentence locations.

## 0.8.0 — Fixed prison annex

Moved new admissions to two fixed cells beside the vanilla prison in Arroyo, Santo Domingo. Added ArchiveXL streaming nodes, separate character-blocking and shooting/visibility collision, and five-wall checks for both `NPCBlocker` and `PlayerBlocker`. Disabled seven nearby vanilla parking-spawn nodes with sector/node guards. Existing sentences continue at their saved locations.

Resource/query readiness is not universal NPC navigation verification. Police clipping reported in 0.7.0 motivated this work and remains part of the behavioural regression checklist; NPC wall clipping is a known current limitation.

## 0.7.0 — Separate confinement cell

Added optional three-/four-star admission to a smaller cell, mandatory property storage for that profile, and facility snapshots. Five stars remain vanilla. The user reported the general flow usable but observed police clipping through confinement walls.

## 0.6.0 — Arrest and property baseline

Consolidated surrender and knockdown arrest, configurable fines/sentences, optional warning/melee control, original-item property return, equipment/quick-slot restoration, Mod Settings bindings, combat restrictions, and independent police suppression. Preserved defaults and save/configuration keys.

Preview.11 completed a 64-entry storage/return cycle without warnings and restored four recorded weapon slots. A legacy held-items save also completed return with legacy warnings.

## Earlier development

The initial fine/debt and sentence loop was followed by original cell assets, native door/sleep integration, save recovery, and sleep alignment. The custom HUD experiment was withdrawn; current beds and doors use native interactions. Legacy sleep-launcher depot paths and the `native_lab` archive name remain for saved references.
