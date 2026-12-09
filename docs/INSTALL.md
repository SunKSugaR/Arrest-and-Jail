# Install Arrest and Jail

Use the runtime ZIP for Vortex or manual installation. The local installer is `Arrest-and-Jail-1.0.0-Vortex.zip`. A release upload of the same installer uses the name `Arrest-and-Jail-1.0.0.zip`. Python is needed only for the optional one-time JSON conversion. GitHub’s automatic **Source code** archives contain the source snapshot.

The accepted gameplay build was tested on Cyberpunk 2077 2.50. Compatibility with 2.51 is unverified.

## Dependencies

Install versions compatible with your game: RED4ext, redscript, Codeware, TweakXL, and ArchiveXL. These frameworks are not bundled in AAJ's ZIP.

Core gameplay runs in redscript with default settings. To customize the full set of gameplay options in game, install CET or Mod Settings. With the CET panel available, use its overlay. Otherwise load a save and open **Pause → Arrest and Jail** for gameplay and recovery. Mod Settings supplies the active gameplay values when present and provides all three key bindings. Native Settings UI offers an additional settings interface for CET users. RedFileSystem enables native text-file diagnostics. EquipmentEx adds optional wardrobe integration.

For optional update checks, install RedHttpClient and RedData. Automatic checks start enabled, including on upgrade. The switch applies to all saves and characters. To disable it for a pinned mod list, turn off **Automatically check for updates (all saves)** in Recovery in either AAJ interface. Manual checks remain available there.

## Vortex

1. Close the game and install the runtime ZIP with Vortex's Install From File action.
2. Disable the previous AAJ version. Keep only one version enabled per profile.
3. Enable the new version and deploy. If you are importing old JSON without CET, complete **Updating and first use** below before launching.

## Manual installation

1. Close the game.
2. Extract the ZIP into the Cyberpunk 2077 installation directory, the folder containing `bin`, `r6`, and `archive`.
3. Merge the package folders with the existing folders. Do not place the entire ZIP or an extra enclosing folder inside `archive/pc/mod`.
4. If you are importing old JSON without CET, complete **Updating and first use** below. Then launch the game and load a save.

Use one installation method for AAJ. Before switching from Vortex to manual installation, remove AAJ in Vortex and deploy its removal. Other mods may remain managed by Vortex.

## Updating and first use

Keep saves, CET bindings, Mod Settings configuration, and AAJ's personal `settings.json`, `prison.json`, and `locations.json`. The runtime ZIP excludes those files. Merge direct edits to the shipped `config.lua` defaults when updating.

To import existing JSON without CET, leave the originals under `bin/x64/plugins/cyber_engine_tweaks/mods/arrest_and_jail`. If you want to use Mod Settings, install it before importing. Close the game, then run the following command from the game directory with Python 3.9 or later before starting the new version.

```powershell
python tools/ArrestAndJail/import_legacy.py
```

The converter checks all present files before creating `r6/tweaks/AAJPersonal/preferences.yaml`. Keep this player-owned file across updates. When Mod Settings is installed, the converter also fills missing AAJ gameplay values in its `red4ext/plugins/mod_settings/user.ini`. Existing menu values, bindings and other mods’ sections are preserved. If you imported with an earlier preview, run the converter again after installing Mod Settings. Make subsequent changes in the menu and select Apply. CET users can continue with their existing JSON reader.

On a save with no native facility preferences, AAJ starts with the imported selection, matching active origin and visit return point. Subsequent changes follow that save. Pre-annex placements and point-only locations are retained in the import and diagnostic report. As in 0.10.2, new admissions use the fixed annex. A serving save supplies its own location and policy.

After an update, start a fresh game process so ArchiveXL and redscript can load the new resources. AAJ follows the game's text language for Chinese/English.

With Mod Settings installed, open **Pause → Mod Settings → Arrest and Jail**, assign separate keys for surrender, payment and emergency release, then select **Apply**. Fresh bindings start unbound. With neither CET nor Mod Settings installed, surrender defaults to **Numpad \*** and the other two start unbound. The AAJ pause menu shows the surrender key. Its **Gameplay settings** page lets you change all three bindings and police warning and melee control for the current save. Beds and doors use normal game interactions.

The prison annex is fixed outside the vanilla prison in Santo Domingo. Use Cell and maintenance to visit or enter without a fine. Three-/four-star confinement admission starts off and can be enabled separately.

## Removal

Abort sleep, finish or emergency-release the sentence, remove cuffs, and confirm all held property has been returned. Save outside the cell and close the game. Back up personal AAJ JSON before removing the mod through Vortex or manually removing the AAJ files listed in the runtime ZIP. If you ran the importer, move `r6/tweaks/AAJPersonal/preferences.yaml` outside the game directory and keep it for a future installation. Keep saves, shared frameworks and the shared Mod Settings `user.ini`.
