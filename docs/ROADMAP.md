# Roadmap

This is planned development, not features included in 0.9.17. Current gameplay is in the [README](../README.md). Enable new workflows only after their facilities, recovery, and actual behaviour are validated.

## Release priorities

- Maintain the [regression suite](TESTING.md) for vendors, keys, clothing/cyberware restrictions, ripperdoc removal, language switching, and save isolation.
- Fix NPC wall clipping and improve asset consistency in the custom annex; investigate future integration with the vanilla prison. Query hits and obstacle handles alone do not establish NPC movement correctness.
- Expand property-fidelity and failure recovery across saves, items, and equipment mods.
- Expand the game/dependency compatibility matrix and maintain the shared Chinese/English localization catalog.
- Broaden cuff testing across male/female V, bodies, thick clothing, movement, sleep, and previews.

## Police behaviour

Validate warning/melee control per actual patrol, tactical, MaxTac, robot, and drone records/abilities. Distinguish pursuit support from arrest authority. A generic police flag is not complete coverage; avoid global civilian/gang changes.

Preserve wanted snapshots, stop participating officers attacking after acceptance, and separate acceptance from safe transfer. Test vehicle impacts, late-arriving officers, obstructions, multiple officers, death, and restricted scenes.

## Facilities and restraints

Investigate a five-star special-offender facility based on the Arasaka ending's space-laboratory room, including streaming/quest dependencies, without starting or advancing that ending. Keep five-star arrest unavailable until admission and return both work.

Explore prison clothing and straitjackets. Verify visible equipment, animation, and actual restrictions separately. Protect player equipment and explicitly track borrowed prison items.

Profiles retain stable IDs and configurable wanted ranges, facilities, fines, custody/restraint policy, and release rules. Snapshot before wanted clearance, reject missing facilities without downgrade, and preserve existing sentences across settings changes.

## Escape and recapture

Planned door hacking should create an opportunity without the sentence immediately relocking the door. Commit escape only when an unreleased prisoner crosses the facility boundary, not on hacking alone. Exclude normal release, emergency recovery, rollback, and scene transitions.

Recapture promotes one category: ordinary to confinement, confinement to special. Use the saved category, not one extra star. Suggested pursuit targets are at least three stars after ordinary escape and five after confinement escape; exact penalties/highest-category policy remain undecided. Persist the case after HUD stars disappear; prevent repeated crossings/loads from promoting twice.

Escape does not return property. Recapture reuses the ledger, storing only newly eligible possessions without duplication. Remove prison police suppression outside so pursuit can resume. Enable escape only once higher-tier facilities, custody recovery, and restraints are usable.

## Blindfold and limited perception

Planned recapture restraints would prevent self-removal, scanning, and quickhacks while allowing limited-range outline perception. Investigate rendering, occlusion, performance, and readability; neither a black screen nor the vanilla scanner automatically meets the design.

Keep beds/doors identifiable and allow movement, sleep, waking, and normal release. Apply only after recapture; provide a usable view if initialization fails. Track AAJ equipment/effects and restore on release, emergency recovery, rollback, and save changes without clearing other mods' effects.

No release date is promised for these items.
