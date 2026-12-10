# Development and release workflow

`tools/release.py` selects the package version explicitly; packages are never selected by modification time. Read the repository's `AGENTS.md` before changing deployment. Player installation instructions are in the [README](../README.md).

## Repository and prerequisites

| Path | Purpose |
|---|---|
| `bin/x64/plugins/cyber_engine_tweaks/mods/arrest_and_jail/` | Optional CET overlay, personal JSON adapter and extended diagnostics |
| `r6/scripts/ArrestAndJail/` | Core gameplay, session commands, settings, pause menu and native diagnostics |
| `tools/ArrestAndJail/import_legacy.py` | One-time import of legacy personal JSON for upgrades without CET |
| `r6/tweaks/ArrestAndJail/items.yaml` | TweakXL inventory items, private slot, icons, prices and vendor items |
| `assets/` | Original model sources, exports, textures, manifests, previews |
| `resources/` | World layout, sleep alignment, compatibility resources |
| `archive/pc/mod/` | Runtime archive/ArchiveXL paths |
| `tools/`, `tests/` | Build, validation, packaging, deployment, regression checks |
| `build/`, `dist/`, `backups/` | Ignored local outputs, packages, backups |
| `.tools/`, `.reference/` | Ignored toolchains and game/reference inputs |

The `lua-archive` branch preserves the original Lua gameplay controllers and their tests. The CET panel reads native session state, submits commands, exchanges settings and facility preferences, and exports diagnostics. The redscript runtime validates restraint records at player attachment and selects admission profiles. Older personal configurations can still supply custom profiles through CET.

Relevant stages require Python, `requirements-dev.txt`, Blender, WolvenKit, REDscript CLI tools, and local game templates. Inspect tool sources for configured paths; this is not a self-contained build from a clean checkout. Do not distribute local references, credentials, personal configuration, logs, or saves. Validation reports record SHA-256 hashes; `.gitattributes` avoids automatic line-ending conversion.

## Runtime invariants

### Admission and save state

The redscript session drives admission, sentencing and checkout. Confirm police clearance, physical arrival and the locked door before charging. The CET overlay submits commands to the same session.

Save-local quest facts use `arrest_jail_v1_` for sentence/debt and location snapshots. Custody has a persistent ledger and original item IDs; manual cuff intent uses `aaj_cuff_manual`. Do not replace save-local progress with global JSON or let a different character inherit memory state. Earlier saves must roll back debt, item ownership, and restraints.

Snapshot the accepted offender profile, wanted level, facility, rules, location, and restraints before clearing wanted status. Later settings changes must not recalculate it. Completion uses an absolute world-time lower bound: retries must not add time twice or move it backwards. Emergency release skips time advancement while retaining paid fines/debt.

### World and native devices

New admissions use `resources/fixed-world/layout.json`. ArchiveXL loads static visual/collision nodes. Codeware still manages bed/door lifecycle; only one facility's device set is active because sleep uses a unique bed tag. Leave the current devices by at least 8 metres before switching. Retain old saved placements until their sentence completes and the player leaves safely.

Use `Simple Environment Collision` for character blocking and `Complex Environment Collision` for shooting/visibility. Test five walls for `NPCBlocker` and `PlayerBlocker` at expected surfaces. An attached anchor or `AlwaysLoaded` flag does not prove distant physics readiness. Cross-city arrival approaches the exterior first. Registered obstacles and query hits do not prove all NPC movement respects walls.

The parking patch disables seven nearby vanilla spawn nodes, guarded by sector/index/type/count in `resources/fixed-world/site-parking.json`. Do not bypass failed guards or replace global collision/navigation data.

Sleep's three baked animation events target the actual bed entity by tag `aaj_lab_bed_anchor_v1`. Keep actor/performer indices, graph references, entry/output lists, and bed-side landing consistent. A completion acknowledgement does not prove correct alignment or restored control.

Keep `arrest_and_jail_native_lab.archive`, legacy depot paths, and the exact compatibility launcher documented in the repository's `resources/native-lab/compat/README.md`. Only v2 is injected; v1 remains for saved references, not reactivation.

### Property and restraints

Transfer complete original `ItemID` instances through the dedicated persistent custody container. Never delete/recreate by TweakDBID, use the player's stash as temporary storage, or clear a ledger to hide an error. Protect quest items, installed cyberware, and equipped non-weapons. Keys have a separate confiscation policy.

Check both sides of transfers and preserve unresolved entries. Internal attachment counters can change; compare effective stats in player context rather than treating raw unequipped reads as item loss. Restore equipment/quick slots after transfer, then verify. Disabling storage must permit pending returns.

Track AAJ's ownership of restrictions and temporary entities. Remove only its own requests/effects, respect occupied slots and other mods' locks, and unwind on load/detach/failure. Cuff unlocking is separate from release and prison combat settings. Preview characters need a different skeleton/graph and preloaded pose. Reset clothing snapshots between saves and wait for EquipmentEx restoration before capture.

## Localization and optional integrations

EquipmentEx is optional. Its imports/API calls are guarded by `@if(ModuleExists("EquipmentEx"))`, with matching absent-module functions. The base item always uses `AttachmentSlots.AAJHandcuffs`; the optional wardrobe adds a second placement slot only when its record exists. `validate_hud.py` compiles without EquipmentEx, both with/without Mod Settings. `validate_installed_scripts.py` also compiles with the installed EquipmentEx integration.

`resources/localization/ui.json` is the source of shared bilingual UI text. Named UI resources use primaryKey=0 so ArchiveXL registers the FNV32/FNV64 aliases required by CName lookups. Numeric item LocKeys retain their shipped IDs. Stable names are used by REDscript, Mod Settings metadata, and Lua. `tools/localization.py --write` regenerates the checked-in bilingual Lua fallback; validation rejects stale generation and mismatched placeholders. Add/edit both languages, preserve numeric item IDs and UI key names, and rebuild handcuff resources to compile UI text alongside item text. The first ArchiveXL language entry is English and supplies the built-in fallback; Chinese routes are explicit. Do not invent locale spellings or manually enumerate languages. Runtime Lua resolves on display/action, rather than caching translated message tables. Native Settings refreshes when its language caption changes.

The release CET panel contains player actions and recovery/support only. Detailed slot/state/resource information stays in exported diagnostics and logs.

## Checks and packaging

Run checks appropriate to the subsystem; see [Testing](TESTING.md). Resource changes require rebuilding/validating actual archives and manifests. `tools/build.py` rejects missing or stale source/resource/script reports.

```powershell
python -m pip install --target .tools -r requirements-dev.txt
python tools/test.py
python -m unittest discover -s tests -p test_localization.py
python -m unittest discover -s tests -p test_deploy.py
python -m unittest discover -s tests -p test_cell_navigation.py
python tools/validate_hud.py
python tools/validate_installed_scripts.py
```

`validate_hud.py` is the historical native-device/script compile check name; it does not imply a custom HUD is shipped. It checks with/without Mod Settings against read-only game/dependency inputs. `validate_installed_scripts.py` uses isolated outputs for related installed scripts.

Asset tools include `build_cell.py` and `export_cell_game.py` (Blender), `validate_cell.py`, `build_cell_game.py`, `validate_cell_game.py`, `align_native_sleep.py`, `build_native_lab.py`, `build_handcuffs.py`, `validate_handcuff_records.py`, `validate_handcuff_pose.py`, `validate_severe_sleep.py`, and `validate_prison_world.py`. Inspect inputs and run dependencies in order; the release workflow does not regenerate every model/reference automatically.

To package validated resources without installing or waiting:

```powershell
python tools/build.py
python tools/package_vortex.py
```

Current outputs:

- `dist/Arrest-and-Jail-1.0.0.zip`: runtime files, README, and consolidated documentation; not a full source checkout.
- `dist/Arrest-and-Jail-1.0.0-Vortex.zip`: runtime files only, for Vortex/manual installation. The installer includes the code license under `tools/ArrestAndJail/LICENSE`. Personal JSON stays outside the package.

When bumping a version, update `tools/release.py`, runtime version strings, README, changelog, Nexus copy, and relevant diagnostic references together. Documentation cleanup alone needs no gameplay version bump or game installation.

## Public release uploads and GitHub

Run `python tools/package_release.py` to prepare the public upload directory without installing anything or waiting for the game. It reuses packaging/hash validation and creates `dist/nexus/1.0.0/` with:

- `Arrest-and-Jail-1.0.0.zip` contains `bin`, `r6`, `archive` and the one-time JSON importer under `tools/ArrestAndJail` at their game-relative paths. Vortex and manual extraction use the same installer.
- `INSTALL.md`, `CHANGELOG.txt`, `NEXUS-SUMMARY.txt`, `NEXUS-FILE-DESCRIPTION.txt` and `HEADER.png` accompany the installer. The live Nexus Description is managed separately.
- `release.json` with the version and source commit, plus `SHA256SUMS.txt` covering the upload files.

The public installer has the same runtime payload as the internal `-Vortex.zip`. Neither bundles frameworks, personal JSON, development tools, backups, or saves. Preserve ZIP entry metadata when packaging so identical validated inputs produce the same installer hash.

Push source to the chosen GitHub repository, then attach the runtime ZIP to a release. GitHub's generated source archives are not installers. The source tree needs local toolchains/game references to build; do not present a clean checkout as a ready-to-install mod or promise a cloud build without those inputs.

`dist`, `build`, `backups`, `.reference`, `.tools`, personal state and credentials are ignored by Git. Prepare the public upload from the intended release commit so `release.json` identifies the packaged source.

## Authorized deployment

For requested gameplay releases, the default workflow is:

```powershell
python tools/build_and_deploy.py
```

It runs deployment/navigation tests, Lua regressions, cuff record/resource/pose checks, sleep/world checks, script compilation, packaging, and verified installation. A failed prerequisite stops deployment. The default game path is in `tools/release.py`; override with `--game`.

```powershell
python tools/build_and_deploy.py --dry-run
python tools/deploy.py --dry-run
python tools/deploy.py
python tools/build_and_deploy.py --no-hot
```

The combined dry run builds/inspects without installation or waiting. Deploy-only dry run inspects the existing explicit runtime ZIP without writes/waits. `--no-hot` always waits for normal game exit.

`tools/build_handcuffs.py` and `tools/validate_handcuff_pose.py` make about 43 WolvenKit calls at roughly 6 seconds of startup each, which was about 220 of the 250 seconds of a full run. Both now reuse their previous validated result when nothing they used has changed. `tools/build_cache.py` records every repository file each step opened, every absolute path it passed to WolvenKit (including the game's base archives by size and timestamp), the tools modules loaded and the WolvenKit build. It also records the digests of the step's outputs. Any difference, a missing output or a failed run reruns the step. Pass `--rebuild` (or set `AAJ_REBUILD=1` for a single tool) to run everything from scratch, for example after updating WolvenKit's own settings outside `.tools`.

The user authorized automatic deployment on 2026-12-04 and running-game installation on 2026-12-06. No new confirmation is needed for this workflow. Before first direct installation, remove AAJ in Vortex and deploy the removal. Other mods may remain Vortex-managed. Stop on remaining AAJ ownership entries/hardlinks and explain the exact condition; never edit Vortex's database, staging, or manifest to bypass checks.

With RedHotTools, replace Lua/REDscript in place and stage changed archives in `archive/pc/hot`; verify the swap within 60 seconds. If hot replacement is unavailable, files are locked, or the swap times out, leave the process waiting for normal exit. Never kill the game.

- `HOT DEPLOYED`: files verified in the running game. Reload scripts through RedHotTools and Lua through CET **Reload all mods**, as applicable. Reload the save for entity, animation, or item changes.
- `WAITING`: keep the command running; it resumes after normal game exit.
- `DEPLOYED`: regular installation verified; the game can launch.

The deployer backs up affected files/receipts under `backups/deploy-*`, checks paths/hashes, holds a lock, and writes `.aaj-deployment.json` in the game root. It preserves saves, bindings, personal JSON, and other mods. Reconcile locally edited runtime files, including `config.lua`, before deployment; do not force overwrite. Retired files are removed only when owned by the previous receipt and unmodified. After abnormal termination, inspect lock/backup before recovery; never remove an active lock.

`recover_vortex_aaj.py` is guarded recovery for a specific historical incident, not a normal installer or ownership-check bypass.

## Documentation policy

Keep player instructions in README, meaningful release changes in Changelog, implementation/release invariants here, evidence/checklists in Testing, and future work in Roadmap. Nexus copy is separate for pasting. Retrieve superseded investigations from Git history instead of shipping repeated preview handoffs indefinitely.
