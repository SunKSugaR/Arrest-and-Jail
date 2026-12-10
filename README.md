# Arrest and Jail

**AI development disclosure:** This project was developed almost entirely (approximately 100%) with AI, using gpt-6-astra, gpt-6.2-astra, gpt-6.1-sol, gpt-6.2-sol, and claude-opus-5.5. The developer performs the in-game testing.

**Custom prison notice:** The current jail is a custom-built annex. No World Builder or similar world-editing tool was used, and the vanilla prison building and interior have not been modified. Integration with the vanilla prison is planned for the future. Known issues include NPCs passing through cell walls and visual inconsistencies from mixed assets.

Give an NCPD pursuit a different ending. Surrender to the police, pay your fine, and serve time in a dedicated holding cell outside Night City's prison. Wait out your sentence or sleep through it, then open the door and walk free.

**Version: 1.0.0 · Cyberpunk 2077 · Windows PC**

AAJ runs its core gameplay in redscript. Surrender, knockdown arrests, fines, custody, sentences, escape, recapture and release work without CET. The optional CET panel sends actions to the same redscript session.

**Languages:** English and Chinese follow the game's text language automatically. Chinese text-language settings use the Chinese catalog; other languages fall back to English. This covers CET controls, Mod Settings, Native Settings UI, notifications, bed and inventory interactions, item descriptions, and the ripperdoc dialog.

## Requirements

Install versions compatible with your game:

- RED4ext
- redscript
- Codeware
- TweakXL
- ArchiveXL

AAJ runs with its default gameplay settings. To customize the full set of gameplay options in game, install Cyber Engine Tweaks (CET) or Mod Settings. Mod Settings also provides all three AAJ key bindings.

**Optional:** CET adds the overlay, its JSON reader and extended diagnostics. Without CET, open Pause → Arrest and Jail. RedFileSystem enables native diagnostic text exports. Native Settings UI provides a CET settings fallback. **EquipmentEx is optional:** it adds the right-wrist wardrobe entry and wardrobe synchronization. Without it, arrest, jail, handcuff models/poses, native inventory equip/unlock, keys, and restrictions use AAJ's independent attachment slot. It is not needed for those features.

Compatibility checks cover builds with and without EquipmentEx and with and without Mod Settings. Police, inventory, wardrobe, body, animation, time, and world-editing mods can affect the same systems. See the [regression guide](docs/TESTING.md) for testing and reporting.

## Installation and updates

Install **`Arrest-and-Jail-1.0.0.zip`** from the release files with Vortex or extract it manually. The accepted gameplay build was tested on Cyberpunk 2077 2.50. Compatibility with 2.51 is unverified. Python is needed only for the optional one-time JSON conversion. See [Installation](docs/INSTALL.md).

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

If you have personal JSON from an earlier version and are upgrading without CET, run the included importer before launch. Fresh installations can start with defaults. With CET installed, its log should report `[Arrest and Jail] v1.0.0 CET panel loaded.`. See [Updating and first use](docs/INSTALL.md#updating-and-first-use).

## Getting started

1. Load a save and open **Pause → Arrest and Jail → Cell and maintenance**. If the AAJ CET panel is available, open its **Facilities** tab instead. Select the ordinary cell and use **Visit cell** or **Enter jail (no fine)**. The building is fixed outside the vanilla prison in Santo Domingo.
2. With Mod Settings installed, find AAJ in the game's **Mod Settings** menu. Assign separate keys for **Surrender**, **Pay outstanding fine**, and **Emergency release / Abort sleep**, then apply the settings. Fresh Mod Settings installations start with all three keys unbound. The AAJ section also controls fines, sentence length, custody and police warning and melee control. Duplicate AAJ bindings do nothing.
3. During an eligible pursuit, surrender to a visible, valid officer within 15 metres by default. Choose **Surrender** from the AAJ panel or use the configured binding. A real knockdown can trigger arrest automatically when a visible, valid officer is within 5 metres; transfer waits until you can safely get up.
4. In jail, wait out the sentence or look at the bed and use the game's normal interaction to sleep. Once the sentence ends, open the door and walk into the outside corridor to finish release.

With neither CET nor Mod Settings installed, the default surrender key is **Numpad \***. Payment and emergency release start unbound. Open **Pause → Arrest and Jail → Gameplay settings** to rebind these actions or toggle police warning and melee control. Save the game to keep changes for that character. You can also select an action directly from the AAJ menu. Beds and doors use the game’s normal interaction binding.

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

Enable three-/four-star admission and complete one normal confinement release in the same save. **Enter jail (no fine)** in the confinement cell also qualifies. In the ordinary cell, use a cyberdeck to quickhack the door while serving. AAJ allows this door action while its combat restriction or handcuffs are active. You can stay inside, sleep, or let the sentence expire after opening it.

Cross the exterior corridor directly in front of the open door before the sentence ends to trigger a three-star pursuit. Held property stays in the vault. Even after losing the stars or reloading, the next eligible one- to four-star arrest uses confinement, with at least the three-star fine and sentence under default rules. Newly acquired eligible possessions join the original ledger. Release returns both batches. While at large, the emergency release action closes the case and starts property recovery.

Walking back through the original cell door with an open ordinary escape case counts as surrender, even after the pursuit ends. AAJ transfers V to confinement and charges the recapture fine once the cell is secured. Returning only as far as the exterior corridor leaves V at large.

After the stars clear, the escape case stays on that save. On foot, V can draw the attention of NCPD officers within 15 metres. Each officer uses the game's detection meter. Break their line of sight while suspicion is building to evade recognition. Once an officer fully detects V, AAJ reports the sighting and restores three stars for an ordinary jailbreak or five for a confinement jailbreak.

If V escapes confinement wearing handcuffs, they stay on through evasion and saving and loading. V can still unlock them with a key or have a ripperdoc remove them.

A direct three- or four-star admission leaves V able to scan. With a cyberdeck, the confinement door costs **6 RAM**. Cross the corridor before the sentence ends to trigger a five-star pursuit. The save keeps the special escape case and held property even if the stars disappear. Space admission is pending. Use emergency release while at large to close the case and recover property.

Recapture after an ordinary escape adds a blindfold for that confinement sentence. The custody blindfold uses the Visor_02_basic_01 military techgoggles model and appears on the inventory and wardrobe puppets. In first person, V sees only a black field with LiDAR-like points on surfaces within the sensing range. Points stay where they were sensed and the oldest are forgotten as new ones arrive. People are red, vehicles amber, and doors, devices, containers and items green. Blindfold sensing range defaults to four metres and can be set from zero (blackout) to ten metres. Entering scanner mode blacks out the scene and displays a centred warning in the scanner UI colours. The blindfold prevents target scans, tags, scan pulses, target switching and quickhack uploads. Sleep at the bed to skip the sentence, then leave through the door. Older in-progress sentences without a recorded recapture keep their prior vision.

## Settings

With the optional RedHttpClient and RedData plugins installed, AAJ checks Nexus Mods automatically by default. To turn this off for every character and save, open **Recovery** in the CET overlay or **Recovery and support** in the AAJ pause menu and turn off **Automatically check for updates (all saves)**. You can still check manually there. When a newer stable release is available and V can use the phone, **AAJ · Updates** sends one bulletin per release in that save.

Use the CET panel or Mod Settings to adjust the full set of gameplay options. When both are installed, Mod Settings supplies the active gameplay values. With CET alone, the panel saves overrides in `settings.json` and reads shipped defaults from `config.lua`. With neither installed, redscript uses its defaults, imported preferences and the limited controls in the pause menu.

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

Use **Pause → Arrest and Jail → Custody restraints**, or the CET **Restraints** tab, to obtain cuffs and a key or try the blindfold outside jail. Return to gameplay and hold the scanner control to check the blackout. **Remove blindfold** restores your previous face gear. You can wear cuffs independently of jail. Click the cuffs in the inventory to equip them, then click again or use a key to attempt unlocking. With EquipmentEx, the right-wrist wardrobe slot follows the same rules.

- Keys are reusable and droppable. Unlocking has a **50% chance of failure**: the key falls at your feet and can be picked up for another attempt.
- General stores and junk vendors are configured to sell loose cuffs for **€$500** and keys for **€$250**. Existing saves may need vendor restocking. Loose cuffs can be dropped. At checkout, the jail records the cuffs carried out of the cell. Your deposited belongings return from the original ledger while outstanding restraints are collected.
- Ordinary jail removes personal cuffs and releases V with the cuffs in the backpack. With property storage enabled, the jail also holds the keys until checkout. With storage off, V keeps the keys. Confinement confiscates keys.
- While cuffed, weapons and active combat cyberware are restricted. Upper-body clothing and outfits cannot be changed; lower-body clothing, headwear, and other unrestricted slots remain usable.
- A ripperdoc offers removal for **€$500** when you open their interface while cuffed. The cuffs remain in your inventory.
- Unlocking during a sentence does not release you. That sentence will not immediately reapply cuffs, but the independent prison combat restriction can still apply.
- Sleep temporarily suspends the arms-behind-back pose while retaining equipped cuffs and restrictions. Normal and emergency release clear sentence restraints.

Use **Emergency remove handcuffs** in either restraint menu for recovery. Manual wear state is saved independently of the automatic confinement-handcuff setting.

The developer tested the 0.9.17 gameplay, including keys, wardrobe/clothing restrictions, cyberware restrictions, and ripperdoc removal. In 0.10.0-preview.3, the developer also confirmed ordinary-cell door hacking, escape and recapture in game. NPC movement around the updated walls still needs in-game testing.

## Troubleshooting and recovery

- **Fine still shows €$1,000 per star after an upgrade.** €$1,000 is the fresh-install default. On a CET-free upgrade, compare `importedFinePerStar` with the effective `finePerStar` in the support export. With Mod Settings installed, check AAJ’s fine in the menu and select **Apply**. The importer fills missing menu values and preserves an existing setting. Fine changes take effect on the next admission.
- **Cell not ready.** Check ArchiveXL loading and exported support logs for `fixedWorld`, `wallNPC` and `wallPlayer`. Both wall-query counts must reach 5. Cross-city transfers approach the prison exterior before waiting for collision readiness. A timeout returns you without charging a fine.
- **Bed or door unavailable:** Use the maintenance retry and check dependencies, redscript logs, and AAJ diagnostics. Initialization is retried without requiring new placement.
- **Stuck sleeping:** Use **Emergency release / Abort sleep** once and wait for control to return. Press again afterwards if emergency release is needed.
- **Property return incomplete:** Keep the save, ledger, and container intact. Use **Recovery → Retry property return** or **Export support logs**. Do not clear the ledger or delete the container.
- **Handcuffs stuck:** Use emergency cuff removal. This does not end a prison sentence.

Emergency release returns you to the pre-arrest position without advancing world time. Paid fines and debt remain, and held property still needs to be returned. During a visit, the emergency action returns you to the pre-visit position.

For bug reports, include game/AAJ/dependency versions, installation method, reproduction steps, relevant CET/redscript logs, AAJ diagnostic exports, and related police, equipment, body, animation, or time mods.

## Uninstalling

Abort sleep, finish or emergency-release the sentence, remove cuffs, and confirm all held property has been returned. Save outside the cell and exit the game. Remove AAJ using the method that installed it.

For manual removal, back up personal JSON from `bin/x64/plugins/cyber_engine_tweaks/mods/arrest_and_jail` first. Remove that AAJ folder, `r6/scripts/ArrestAndJail`, `r6/tweaks/ArrestAndJail/items.yaml`, `tools/ArrestAndJail/import_legacy.py`, `tools/ArrestAndJail/LICENSE` and the following files from `archive/pc/mod`.

- `arrest_and_jail_cell.archive`
- `arrest_and_jail_native_lab.archive`
- `arrest_and_jail_native_lab.archive.xl`
- `arrest_and_jail_handcuffs.archive`

If you used the importer, keep a backup of `r6/tweaks/AAJPersonal/preferences.yaml` and move it outside the game directory when uninstalling. Keep your saves, shared frameworks and the shared Mod Settings `user.ini`. The `native_lab` archive name is intentional and retained for save compatibility.

## Code license and asset credits

AAJ's own scripts and tools are licensed under MIT. This license does not cover models, textures, animations, icons, or other game assets. See the [MIT license](LICENSE).

The handcuff meshes and inventory icon derive from Cyberpunk 2077's handcuff prop. The behind-the-back cuff pose adapts a game animation. CD PROJEKT RED retains its rights in the original game assets.

## Project documentation

- [Installation](docs/INSTALL.md)
- [Changelog](docs/CHANGELOG.txt)
- [Development, packaging, and deployment](docs/DEVELOPMENT.md)
- [Regression checklist and test record](docs/TESTING.md)
- [Roadmap](docs/ROADMAP.md)
- [Online Nexus description snapshot in BBCode](docs/nexus/description-baseline.bbcode) and [short summary](docs/NEXUS-SUMMARY.txt)

To prepare public release files without installing, run `python tools/package_release.py`; upload artifacts appear under `dist/nexus/1.0.0/`. The local development/deployment workflow remains `python tools/build_and_deploy.py`. See the development guide for prerequisites.
