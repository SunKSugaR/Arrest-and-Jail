# Roadmap

This roadmap tracks the next steps after 0.10.2. Current gameplay is in the [README](../README.md). Enable new workflows only after their facilities, recovery, and actual behaviour are validated.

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

The ordinary-to-confinement path is part of 0.10.0. Continue checking the scanner action, corridor crossing, pursuit and both batches of stored property when updating either facility.

Confinement escape now requests five stars and retains a special escape case after heat loss. Connect that case to the space laboratory once admission, safe return and property recovery work. Preserve the ledger across the transfer and prevent lower-tier bookings while the case is open.

## Blindfold and limited perception

Version 0.10.0 applies the blindfold on recapture after ordinary escape. Check bed and door object outlines, scanner blackout, prompt readability and performance in game. Test sleep, waking, release, emergency recovery and save changes with both handcuffs and combat restrictions disabled. Verify the face garment on both body types in inventory, the native wardrobe and EquipmentEx.

No release date is promised for these items.
