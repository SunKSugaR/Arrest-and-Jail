# Install Arrest and Jail

Download **Arrest-and-Jail-0.10.0-preview.3.zip** from the Nexus Files page or the GitHub release assets. This is the ready-to-install runtime ZIP. Players do not need Python, Blender, WolvenKit, the source repository, or any build/deployment scripts.

The developer's `Arrest-and-Jail-0.10.0-preview.3-Vortex.zip` contains the same runtime files and is also valid for Vortex or manual installation. GitHub's automatic **Source code** archives and **Code → Download ZIP** are source snapshots, not mod installers.

## Dependencies

Install versions compatible with your game: Cyber Engine Tweaks, RED4ext, redscript, Codeware, TweakXL, and ArchiveXL. These frameworks are not bundled in AAJ's ZIP.

Mod Settings is recommended for options and custom keys. EquipmentEx is optional and adds wardrobe integration; inventory cuffs and the arrest/jail loop work without it. Native Settings UI is an optional settings fallback.

## Vortex

1. Close the game and install the runtime ZIP with Vortex's Install From File action.
2. Disable the previous AAJ version. Keep only one version enabled per profile.
3. Enable the new version and deploy, then launch the game.

## Manual installation

1. Close the game.
2. Extract the ZIP into the Cyberpunk 2077 installation directory, the folder containing `bin`, `r6`, and `archive`.
3. Merge the package folders with the existing folders. Do not place the entire ZIP or an extra enclosing folder inside `archive/pc/mod`.
4. Launch the game. CET should log `[Arrest and Jail] v0.10.0-preview.3 loaded`.

Use one installation method for AAJ. Before switching from Vortex to manual installation, remove AAJ in Vortex and deploy its removal. Other mods may remain managed by Vortex.

## Updating and first use

Keep saves, CET bindings, Mod Settings configuration, and AAJ's personal `settings.json`, `prison.json`, and `locations.json`. The runtime ZIP excludes those files. Merge direct edits to the shipped `config.lua` defaults when updating.

After an update, start a fresh game process so ArchiveXL and redscript can load the new resources. AAJ follows the game's text language for Chinese/English.

In Mod Settings, assign separate keys to Surrender, Pay outstanding fine, and Emergency release / Abort sleep. They are unbound on a fresh install. Without Mod Settings, use CET's AAJ controls. Beds and doors use normal game interactions.

The prison annex is fixed outside the vanilla prison in Santo Domingo. Use Cell and maintenance to visit or enter without a fine. Three-/four-star confinement admission starts off and can be enabled separately.

## Removal

Abort sleep, finish or emergency-release the sentence, remove cuffs, and return all held property. Save outside the cell and close the game before removing AAJ with its installation method. Keep shared dependencies used by other mods. Full troubleshooting and manual file-removal instructions are in the project README and Nexus description.
