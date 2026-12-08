# Arrest and Jail

**AI development disclosure:** This project was developed almost entirely (approximately 100%) with AI, using gpt-6-astra, gpt-6.2-astra, gpt-6.1-sol, gpt-6.2-sol, and claude-opus-5.5. The developer performs the in-game testing.

**Custom prison notice:** The current jail is a custom-built annex. No World Builder or similar world-editing tool was used, and the vanilla prison building and interior have not been modified. Integration with the vanilla prison is planned for the future. Known issues include NPCs passing through cell walls and visual inconsistencies from mixed assets.

Give an NCPD pursuit a different ending. Surrender to the police, pay your fine, and serve time in a dedicated holding cell outside Night City's prison. Wait out your sentence or sleep through it, then open the door and walk free.

**Version: 1.0.0-preview.1 · Cyberpunk 2077 · Windows PC**

AAJ includes arrest on knockdown, a separate confinement cell for higher wanted levels, optional property storage, and wearable handcuffs with keys. Fines, sentence lengths, and several restrictions are configurable.

**Languages:** English and Chinese follow the game's text language automatically. Chinese text-language settings use the Chinese catalog; other languages fall back to English. This covers CET controls, Mod Settings, Native Settings UI, notifications, bed and inventory interactions, item descriptions, and the ripperdoc dialog.

## Requirements

Install versions compatible with your game:

- Cyber Engine Tweaks (CET)
- RED4ext
- redscript
- Codeware
- TweakXL
- ArchiveXL

**Recommended:** Mod Settings, for in-game options and custom AAJ key bindings.

**Optional:** Native Settings UI provides a settings fallback. **EquipmentEx is optional:** it adds the right-wrist wardrobe entry and wardrobe synchronization. Without it, arrest, jail, handcuff models/poses, native inventory equip/unlock, keys, and restrictions use AAJ's independent attachment slot. It is not needed for those features.

Compatibility checks cover builds with and without EquipmentEx and with and without Mod Settings. Police, inventory, wardrobe, body, animation, time, and world-editing mods can affect the same systems. See the [regression guide](docs/TESTING.md) for testing and reporting.

## Installation and updates

Download **`Arrest-and-Jail-1.0.0-preview.1.zip` from Nexus or GitHub release assets**. This is the ready-to-install runtime package; players do not need Python or build tools. The developer package named `Arrest-and-Jail-1.0.0-preview.1-Vortex.zip` contains the same runtime files. GitHub's **Code → Download ZIP** and automatic **Source code** assets are source snapshots, not installers. See [Installation](docs/INSTALL.md).

### Vortex

1. Close the game and install the runtime ZIP from file.
2. Disable the previous AAJ version. Enable only one AAJ version per profile.
3. Deploy through Vortex, then launch the game.

### Manual installation

1. Close the game.
2. Extract the runtime ZIP into the Cyberpunk 2077 installation directory, the folder containing `bin`, `r6`, and `archive`.
3. Merge the package's folders with those existing folders.

Use one installation method for AAJ. When switching away from Vortex, remove AAJ in Vortex and deploy that removal before installing manually. Other mods can remain Vortex-managed.

Keep your saves, CET bindings, Mod Settings configuration, and AAJ's `settings.json`, `prison.json`, and `locations.json`. The runtime ZIP does not include these personal files. If you edited `config.lua` directly, merge your changes when upgrading; it contains shipped defaults. Existing sentences retain their saved location and rules until release.

The CET startup log should report `[Arrest and Jail] v1.0.0-preview.1 loaded`.

## Getting started

1. Open the CET overlay and find **Arrest and Jail**. **Cell status** shows the active facility and its readiness. On the **Facilities** tab, select the ordinary cell and use **Visit cell** or **Enter jail (no fine)** to check the facility. The building is fixed outside the vanilla prison in Santo Domingo; no placement step is needed.
2. With Mod Settings installed, find AAJ in the game's **Mod Settings** menu. Assign separate keys for **Surrender**, **Pay outstanding fine**, and **Emergency release / Abort sleep**, then apply the settings. All three are unbound on a fresh installation. Duplicate AAJ bindings do nothing.
3. During an eligible pursuit, surrender to a visible, valid officer within 15 metres by default. Choose **Surrender** from the AAJ panel or use the configured binding. A real knockdown can trigger arrest automatically when a visible, valid officer is within 5 metres; transfer waits until you can safely get up.
4. In jail, wait out the sentence or look at the bed and use the game's normal interaction to sleep. Once the sentence ends, open the door and walk into the outside corridor to finish release.

When the AAJ CET panel is available, use its action buttons. If the panel is unavailable, **Pause > Arrest and Jail** provides the fallback controls, current debt and a read-only collision status for both fixed cells. Sentence operations still require the CET controller in this build. Browsing the menu costs nothing. Beds and doors always use the game's normal interaction binding.

## Arrests, fines, and sentences

| Wanted level | Facility | Default fine | Active sentence | Minimum world time served |
|---|---|---:|---:|---:|
| 1 star | Ordinary cell | €$1,000 | 60 seconds | 6 hours |
| 2 stars | Ordinary cell | €$2,000 | 120 seconds | 12 hours |
| 3 stars | Confinement cell, when enabled and ready | €$3,000 | 180 seconds | 18 hours |
| 4 stars | Confinement cell, when enabled and ready | €$4,000 | 240 seconds | 24 hours |
| 5 stars | Vanilla pursuit continues | — | — | — |

Three- and four-star admission is **off by default**. Select and test the confinement cell before enabling it. This smaller cell has a bed, lighting, and a native door. Its admission policy includes property storage and, by default, handcuffs. An unavailable confinement cell does not send higher-level offenders to the ordinary cell instead.

Knockdown arrest responds to actual knockdowns, including eligible vehicle impacts during a pursuit. It is not a replacement for death.

The fine is charged after police clearance, arrival, and the locked cell door are confirmed. If you cannot afford the full fine, your available balance is taken and the remainder becomes debt in the current save. Later income is not automatically collected; use **Pay outstanding fine** to pay it down.

Countdown pauses in menus and other blocked states. Completing sleep settles the remaining sentence after the lie-down, wake-up, and landing sequence. Aborting sleep does not skip time or clear the remaining sentence. Normal completion uses a fixed world-time target, so time is not added twice and never moves backwards.

Sentences, debt, and the property ledger follow the game save. Loading an earlier save restores its earlier state.

## Escape and recapture

Enable three-/four-star admission and complete one normal confinement release in the same save. The CET no-fine admission also qualifies. In the ordinary cell, use a cyberdeck to quickhack the door while serving. AAJ allows this door action while its combat restriction or handcuffs are active. You can stay inside, sleep, or let the sentence expire after opening it.

Cross the exterior corridor directly in front of the open door before the sentence ends to trigger a three-star pursuit. Held property stays in the vault. Even after losing the stars or reloading, the next eligible one- to four-star arrest uses confinement, with at least the three-star fine and sentence under default rules. Newly acquired eligible possessions join the original ledger. Release returns both batches. While at large, the emergency release action closes the case and starts property recovery.

A direct three- or four-star admission leaves V able to scan. With a cyberdeck, the confinement door costs **6 RAM**. Cross the corridor before the sentence ends to trigger a five-star pursuit. The save keeps the special escape case and held property even if the stars disappear. Space admission is pending. Use emergency release while at large to close the case and recover property.

Recapture after an ordinary escape adds a blindfold for that confinement sentence. The face-slot visor appears on the inventory and wardrobe puppets. In first person, the bed and door show dim object outlines within four metres. Nearby devices and characters can also show outlines when looked at. Entering scanner mode blacks out those contours too and displays a centred warning in the scanner UI colours. The blindfold prevents target scans, tags, scan pulses, target switching and quickhack uploads. Sleep at the bed to skip the sentence, then leave through the door. Older in-progress sentences without a recorded recapture keep their prior vision.

## Settings

Mod Settings is the preferred interface. Without it, gameplay options fall back to Native Settings UI, then CET. Fallback overrides are saved in `settings.json`; `config.lua` supplies defaults and advanced values.

| Option | Fresh-install default | Effect |
|---|---|---|
| Three- and four-star admission | Off | Uses the separate confinement cell |
| Arrest on knockdown | On | Accepts eligible knockdowns near a visible officer |
| Police warning and melee control | Off | Adds a surrender warning and attempts melee control; requires arrest on knockdown |
| Store property on admission | Off | Stores supported items for ordinary admissions and returns the originals on release |
| Restrict combat while serving | Off | Restricts weapons, fists, throwing, active combat cyberware, and quickhacks |
| Suspend police pursuit while confined | Off | Applies AAJ's police suppression inside the confinement area |
| Handcuffs for confinement sentences | On | Applies cuffs to new eligible confinement sentences |

The confinement profile stores property even when ordinary-admission storage is off. Storage protects quest items, installed cyberware, and equipped non-weapons. Supported grenades and inhaler/injector healing items are included; return attempts to restore equipment and quick slots. Turning storage off does not cancel an existing return obligation.

Combat restriction and police suppression are separate switches and can be changed while serving. Movement, looking around, ordinary scanning, sleep, and door interaction remain available. Fine and sentence changes apply to the next admission.

## Handcuffs and keys

Use CET's **Restraints** tab to obtain cuffs and a key, or select **Wear blindfold** to test it outside jail. Close CET and hold the scanner control to check the blackout. Reopen the panel and select **Remove blindfold** to restore your previous face gear. You can wear cuffs independently of jail. Click the cuffs in the inventory to equip them; click again or use a key to attempt unlocking. With EquipmentEx, the right-wrist wardrobe slot follows the same wear and unlock rules.

- Keys are reusable and droppable. Unlocking has a **50% chance of failure**: the key falls at your feet and can be picked up for another attempt.
- General stores and junk vendors are configured to sell loose cuffs for **€$500** and keys for **€$250**. Existing saves may need vendor restocking. Loose cuffs can be dropped. At checkout, the jail records the cuffs carried out of the cell. Your deposited belongings return from the original ledger while outstanding restraints are collected.
- Keys are confiscated on admission and are not returned through property storage.
- While cuffed, weapons and active combat cyberware are restricted. Upper-body clothing and outfits cannot be changed; lower-body clothing, headwear, and other unrestricted slots remain usable.
- A ripperdoc offers removal for **€$500** when you open their interface while cuffed. The cuffs remain in your inventory.
- Unlocking during a sentence does not release you. That sentence will not immediately reapply cuffs, but the independent prison combat restriction can still apply.
- Sleep temporarily suspends the arms-behind-back pose while retaining equipped cuffs and restrictions. Normal and emergency release clear sentence restraints.

The CET **Emergency remove handcuffs (test)** control is available for recovery. Manual wear state is saved independently of the automatic confinement-handcuff setting.

The developer tested the 0.9.17 gameplay, including keys, wardrobe/clothing restrictions, cyberware restrictions, and ripperdoc removal. In 0.10.0-preview.3, the developer also confirmed ordinary-cell door hacking, escape and recapture in game. NPC movement around the updated walls still needs in-game testing.

## Troubleshooting and recovery

- **Cell not ready:** Check ArchiveXL loading and exported support logs: `fixedWorld`, `wallNPC`, and `wallPlayer`. Both wall-query counts must reach 5. Cross-city transfers approach the prison exterior before waiting for collision readiness; a timeout returns you without charging a fine. Deleting location files does not repair the fixed building.
- **Bed or door unavailable:** Use the maintenance retry and check dependencies, redscript logs, and AAJ diagnostics. Initialization is retried without requiring new placement.
- **Stuck sleeping:** Use **Emergency release / Abort sleep** once and wait for control to return. Press again afterwards if emergency release is needed.
- **Property return incomplete:** Keep the save, ledger, and container intact. Use **Recovery → Retry property return** or **Export support logs**. Do not clear the ledger or delete the container.
- **Handcuffs stuck:** Use emergency cuff removal. This does not end a prison sentence.

Emergency release returns you to the pre-arrest position without advancing world time. Paid fines and debt remain, and held property still needs to be returned. During a visit, the emergency action returns you to the pre-visit position.

For bug reports, include game/AAJ/dependency versions, installation method, reproduction steps, relevant CET/redscript logs, AAJ diagnostic exports, and related police, equipment, body, animation, or time mods.

## Uninstalling

Abort sleep, finish or emergency-release the sentence, remove cuffs, and confirm all held property has been returned. Save outside the cell and exit the game. Remove AAJ using the method that installed it.

For manual removal, remove only AAJ's CET folder `bin/x64/plugins/cyber_engine_tweaks/mods/arrest_and_jail`, REDscript folder `r6/scripts/ArrestAndJail`, item definitions `r6/tweaks/ArrestAndJail/items.yaml`, and these files from `archive/pc/mod`:

- `arrest_and_jail_cell.archive`
- `arrest_and_jail_native_lab.archive`
- `arrest_and_jail_native_lab.archive.xl`
- `arrest_and_jail_handcuffs.archive`

Back up personal JSON configuration before removing the CET folder if you want to retain it. Keep saves and shared dependencies used by other mods. The `native_lab` archive name is intentional and retained for save compatibility. A small site patch disables seven nearby parking-spawn nodes to keep the annex clear; it does not alter the vanilla prison building or interior.

## Project documentation

- [Installation](docs/INSTALL.md)
- [Changelog](docs/CHANGELOG.txt)
- [Development, packaging, and deployment](docs/DEVELOPMENT.md)
- [Regression checklist and test record](docs/TESTING.md)
- [Roadmap](docs/ROADMAP.md)
- [Online Nexus description snapshot in BBCode](docs/nexus/description-baseline.bbcode) and [short summary](docs/NEXUS-SUMMARY.txt)

To prepare public release files without installing, run `python tools/package_release.py`; upload artifacts appear under `dist/nexus/1.0.0-preview.1/`. The local development/deployment workflow remains `python tools/build_and_deploy.py`. See the development guide for prerequisites.
