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

## Integration API for other mods

Grow a documented redscript API as each gameplay system moves to its native owner. Today an integration with AAJ installed can call `AAJHandcuffEquipment.IsEquipped(player)` before starting an action that needs free hands. It checks the equipped item and continues to report cuffs while sleep suspends the pose. The following extensions are planned.

1. **Read player state.** Start with worn restraints, the sentence phase and the current facility. Add an open escape case and, once bounty gameplay exists, bounty status and the wanted level on recognition. Publish what each value means, which API version introduced it, and how a caller detects an unavailable session during loading. Keep queries free of gameplay side effects. Give authors of optional integrations an example that works with AAJ installed and absent.
2. **Offer tags where they help optional integrations.** The vanilla query `StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"AAJ_Cuffed")` could let a mod check for cuffs without importing an AAJ script class. `AAJ_Cuffed` is a candidate tag. AAJ would apply its own marker effect after confirming equipped cuffs, remove it on unlock and reconcile it from equipment on load. Prototype the marker with no animation, stat or control changes. Test manual and sentence cuffs, pose suspension, unlock and a switch to an uncuffed save. Keep multi-valued state such as the sentence phase in the query API.
3. **Accept requests to change state.** Start with a request to wear owned cuffs or attempt a normal key unlock. Route each request to the same equipment and custody rules used by the player controls. Return an outcome that distinguishes refusal, pending equipment work and completion. For example, a dropped key is a completed unlock attempt and the player is still cuffed. Let callers read back the resulting state. Later sentence or release requests should go through the sentence owner so retries and save switches cannot repeat charges or property transfers.

Use the phone or smoking interaction as the first consumer example. Check for cuffs before spawning a prop, consuming an item or starting the animation. After unlocking, a fresh input starts the action. Publishing the query gives the action's author a way to opt in.

## Facilities and restraints

Investigate a five-star special-offender facility based on the Arasaka ending's space-laboratory room, including streaming/quest dependencies, without starting or advancing that ending. Keep five-star arrest unavailable until admission and return both work.

Explore prison clothing and straitjackets. Verify visible equipment, animation, and actual restrictions separately. Protect player equipment and explicitly track borrowed prison items.

Profiles retain stable IDs and configurable wanted ranges, facilities, fines, custody/restraint policy, and release rules. Snapshot before wanted clearance, reject missing facilities without downgrade, and preserve existing sentences across settings changes.

## Escape and recapture

The ordinary-to-confinement path is part of 0.10.0. Continue checking the scanner action, corridor crossing, pursuit and both batches of stored property when updating either facility.

Confinement escape now requests five stars and retains a special escape case after heat loss. Connect that case to the space laboratory once admission, safe return and property recovery work. Preserve the ledger across the transfer and prevent lower-tier bookings while the case is open.

### Planned after the redscript migration

The player reported crossing the open cell door to escape, immediately stepping back inside, waiting there until the NCPD search ended, and walking out again without a new pursuit. AAJ already keeps an escape case in the save after heat decays. The proposed gameplay gives that case two outcomes.

- **Return to custody.** Once the outward crossing has registered an escape, detect re-entry into the cell the player escaped from, including while police are still searching. Treat a voluntary return as recapture and transfer the player to the next security tier. Ordinary escape leads to confinement. Confinement escape leads to special custody once that facility supports admission. Keep the case and stored property intact if transfer cannot finish.
- **Bounty after evasion.** If the player evades the pursuit outside custody and heat falls to zero, keep a bounty on that save. An NCPD officer who subsequently sees and recognizes the player restarts pursuit at the escape's wanted level. The current levels are three stars for an ordinary escape and five for a confinement escape.

Explore civilian reports as an optional extension. A witness could recognize the fugitive from the bounty or notice visible handcuffs on a fugitive in the street. Use the equipped-cuff query for the restraint cue and require an open bounty and a witness who can see the player. Manually worn cuffs alone should leave free play unaffected. Civilian recognition conditions and the delay before a report reaches NCPD remain design decisions.

Future playtests should cover immediate re-entry, evasion followed by an officer sighting, and a civilian seeing a cuffed fugitive. Reload after heat loss and switch characters to check bounty persistence and isolation. Repeated sightings during one encounter should start one pursuit, and crossing the doorway twice should never duplicate a custody transfer.

## Blindfold and limited perception

Version 0.10.0 applies the blindfold on recapture after ordinary escape. Check bed and door object outlines, scanner blackout, prompt readability and performance in game. Test sleep, waking, release, emergency recovery and save changes with both handcuffs and combat restrictions disabled. Verify the face garment on both body types in inventory, the native wardrobe and EquipmentEx.

No release date is promised for these items.
