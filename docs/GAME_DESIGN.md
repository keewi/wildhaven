# Wildhaven game design (v1 milestone)

An original isometric zoo-management game for macOS. The player builds enclosures, adopts animals,
keeps them happy, attracts guests and balances the budget.

## Core loop
1. Paint terrain and build fences to make enclosures.
2. Decorate with scenery, shelters and toys the species likes.
3. Adopt animals into the enclosure.
4. Build paths, food/drink stands, restrooms, benches and trash cans for guests.
5. Hire keepers and maintenance workers.
6. Guests pay admission, buy things and donate when they see happy animals.
7. The zoo rating rises, more guests arrive, and the player expands.

## Time
- 1 game day = 30 real seconds at normal speed (`ZooClock.secondsPerDay`). Guest visits are paced in real time (12 s "guest days") so they don't stretch with the calendar. Animals leave dung once a day. Speeds: paused, 1×, 2×, 4×.
- Months are 30 days. On each new month: pay salaries, upkeep and animal food; archive the ledger to `history`;
  post a monthly summary message.

## Map and building
- Grid of tiles (scenario sets size). Guests arrive and leave at `entranceTile` (bottom edge centre). The starter map
  has a path from the entrance into the map and an entrance gate object.
- Terrain paint: click-drag a rectangle. Paths are terrain `.path`.
- Fences sit on tile edges. Drag along a straight line of edges.
- An **enclosure** is a 4-connected region of non-path tiles fully closed by fences (a fence that later breaks keeps the
  enclosure as a breached enclosure with the same id, so animals can escape through the gap; removing a fence opens it for good), that does not touch the map
  border and has at most 600 tiles. Recompute whenever fences or terrain change. Enclosures keep their id/name/food when
  the tile set substantially overlaps the previous one.
- Objects are 1×1. Guest buildings go on a non-path, non-enclosure tile adjacent to a path. Benches and trash cans go on
  path tiles. Scenery, shelters and toys go anywhere that isn't a path (usually inside enclosures).
- Bulldoze removes an object (50% refund) or turns a path back to grass. Removing fences refunds 25%.
- You can only adopt an animal onto a tile inside an enclosure.

## Animals
- Needs (0...1, 1 = satisfied): hunger, thirst, energy, social, environment, fun, health.
  - hunger falls ~0.5/day; eating at the enclosure feeding spot uses `Enclosure.food` (keepers refill to 1).
  - thirst falls ~0.6/day; drinking requires a water tile in or next to the enclosure (else thirst slowly recovers
    via keeper water troughs at 50% rate if food > 0).
  - energy falls during the day; sleeping restores it.
  - social: in range [groupMin, groupMax] of same species in enclosure = 1; fewer/more lowers it.
  - environment = terrain match (1 - half the L1 distance between preferred shares and actual shares) × space factor
    (enough tiles per animal) × (dung penalty) + liked-object bonus.
  - fun: enrichment toys and liked objects.
  - health falls if hunger or thirst stay near 0 or the enclosure is very dirty.
- happiness = weighted average (hunger .2, thirst .15, social .15, environment .25, fun .1, health .15).
- Behaviour state machine: wander to random enclosure tiles, eat when hungry, drink when thirsty, sleep when tired,
  play near toys, swim (swimmers) in water. Produce dung about twice a day.
- Breeding: a happy (> 0.75) adult female with an adult male of the same species and room in the enclosure may become
  pregnant; after `gestationDays` a baby appears. Post a message.
- Escapes: if a fence on the enclosure boundary is broken, an unhappy animal can walk through it and becomes `escaped`.
  Guests near escaped animals get scared. Keepers recapture (return the animal to its enclosure).
- Enclosure suitability report per species, with plain-language issues, e.g. "Elephants want more water",
  "Zebras feel lonely, add 2 more", "Too small for 3 lions".

## Guests
- Arrival rate per guest day ≈ base 24 × (0.4 + rating/100) × (0.2 + 0.15 × species exhibited, capped at 1.5), lower when
  admission is high (> $25 reduces arrivals linearly to 30% at $60). Max guests depends on rating (100 + 4 × rating).
- Pay admission on entry. Start with $20–$80.
- Needs: hunger, thirst, energy, bladder, happiness. They look for animals they haven't seen (walk to an enclosure's
  viewing tiles), food/drink stands when hungry/thirsty, restrooms, benches when tired.
- Viewing: happiness rises with species popularity × animal happiness; donate ($1–$5) sometimes when animals are happy.
- Unhappy from: dirty paths (litter), long walks with nothing to see, unmet needs, escaped animals, broken things.
- Litter: after eating/drinking they carry trash; drop it if no trash can within ~6 tiles.
- Leave when tired, out of money, satisfied after seeing everything, or very unhappy. Walk back to the entrance and vanish.
- Thoughts (shown in the info panel): "I loved the elephants!", "This path is so dirty", "I can't find a restroom",
  "I'm hungry", "That was expensive".

## Staff
- Keeper ($1,200/mo): feed enclosures with food < 0.4 (walk to an enclosure tile, work 3s, set food = 1), clean dung
  (walk to it, 1.5s, remove), recapture escaped animals. Respect `assignedEnclosures` if set.
- Maintenance ($900/mo): repair fences with health < 0.6 (walk to adjacent tile, 3s, health = 1), empty trash cans
  (dirtiness > 0.5), clean restrooms, pick up litter on paths.
- Staff walk anywhere on land (they use gates), choose the nearest highest-priority task, and wander near paths when idle.

## Economy
- Income: admissions, concessions (stand `salePrice`), gift shop, donations.
- Expenses: construction, adoptions, salaries, upkeep (`upkeepPerMonth`), animal food (`foodCostPerMonth`).
- If cash < 0 for 3 months in a scenario, the scenario is failed.

## Zoo rating (0–100)
40% average animal happiness, 30% average guest happiness, 15% cleanliness (litter and dung per guest/animal),
15% variety and amenities (species count, having food/drink/restroom). Smoothly approaches its target (no jumps).

## Scenarios
Goals in `ScenarioCatalog`. Check daily; when all are met post a celebration message and set `goalsMet`.
If the deadline passes first, set `scenarioFailed`. Sandbox has no goals.
