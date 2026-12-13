# Wildhaven art direction

Locked with the owner on 2026-12-02 after several rounds of mockups. All art is original and
generated procedurally in code (Core Graphics + Core Image) by `WildArt`. No external image files.

## The look in one sentence

A soft, painterly isometric zoo: everything is fully blended with smooth gradients and soft edges,
and **characters (animals, guests, staff) are pulled forward with a thin warm-grey outline and a soft drop shadow**,
while scenery and ground never get outlines.

## Rules

### Everything
- No flat fills. Every shape shades smoothly from a lit side to a shadow side (radial or linear gradients).
- Light comes from the **top right** (screen space). Lit side = top/right, shadow side = bottom/left.
- Soft highlights and shadows are blurred shapes clipped inside the silhouette, not hard-edged shapes.
- A faint paper-grain noise (≈10–12% opacity, warm brown) over each sprite keeps it painterly.
- Bake at 3× (`SpriteFactory.bakeScale`) so sprites stay crisp on Retina and when zoomed.

### Scenery and ground (terrain, trees, rocks, bushes, fences, buildings)
- Fully blended: soft edges (≈0.75pt blur on the finished sprite at 1× scale), blurred interior color patches.
- **No outline.** No drop shadow; instead a soft blurred cast shadow on the ground offset down-left.
- Terrain tiles: painterly mottling (several large blurred blobs of lighter/darker tones), occasional soft
  grass/texture dabs. 4 variants per terrain so repetition isn't obvious. Tile edges feather slightly so
  neighbouring terrains blend instead of meeting in hard lines.
- Fences read clearly but softly: posts with a lit side, rails with a highlight. Damaged = sagging/missing rail, grey-brown.

### Characters (animals, guests, staff)
- Sharp, not blurred. Same gradient shading as everything else.
- Slightly cooler and more saturated than the ground so they separate from the warm green/gold background.
- **Thin warm-grey outline**: `#5E544B`, about **0.40pt visible at 1×** (stroke the silhouette at ~0.9pt behind the fill,
  so half shows). A hairline (~0.35pt) on major inner shapes like ears and near legs.
- **Drop shadow**: the silhouette, filled `#1A1410`, offset (-2.6pt, -2.4pt in screen space, i.e. down-left
  away from the sun), Gaussian blur ≈1.5pt, 42% opacity.
- Small warm rim light (`#FFF2D8`, blurred) along the top edge.
- Tiny contact shadow under feet (dark, blurred, ~35% opacity).
- Eyes: small dark dot with a white catch-light.

## Palette (starting points, not limits)

| Thing | Colors |
|---|---|
| Sky/background | `#F2D6B8` → `#F4EBDD` |
| Grass | light `#D3E3B3`, mid `#A9C48A`, dark `#7FA066` |
| Savanna | `#E3D59A`, `#C9B46E`, `#A8934F` |
| Dirt | `#C9A27A`, `#A9825C`, `#7E6044` |
| Sand | `#F0E0BE`, `#E2CDA3`, `#C9B183` |
| Rock ground | `#BDB6AA`, `#A39C90`, `#857E73` |
| Snow | `#F7F8FA`, `#E3EAF0`, `#C6D2DC` |
| Water | `#D8ECF2`, `#A2C9D7`, `#7397A6` (soft highlight streaks) |
| Path | `#F0E0BE` centre, `#DCC49A` edges, a few pebble dots `#C8B288` |
| Tree foliage | `#C3DDA2`, `#82A96C`, `#466F3C` |
| Wood | `#5A412D`, `#94735A`, `#6B4E37` |
| Elephant | `#E6E3E1`, `#A8A3A4`, `#666167` (cool grey) |
| Guest skin tones | varied, warm, e.g. `#F6D8BC`/`#CF9F80`, `#D9A77E`/`#9C6B47`, `#8D5A3B`/`#5E3A24` |
| Outline | `#5E544B` (warm grey; was `#111111` until 2026-12-12) |

## Sprite geometry contract (must match `WildCore.Iso` and `SpriteKey`)

- Tile diamond: 64×32pt at zoom 1. Terrain anchor = centre (0.5, 0.5).
- Fence on a **north** edge = the diamond's **top-right** edge; **west** edge = **top-left** edge.
  The renderer places a fence sprite at the screen position of the edge midpoint; the anchor should be the
  point on the sprite that sits on that midpoint at ground level.
- Objects, animals and people: anchor = the point touching the ground (bottom centre-ish). Sizes in points
  roughly: tree 40–60 tall, bush 18, building 56×56, bench 24, elephant ~44 wide, lion ~30, zebra ~30,
  giraffe ~48 tall, penguin ~12, guest ~14 tall, staff ~15 tall. Babies ≈ 60%.
- Characters face **right**; the renderer mirrors them for left.
- Walk cycles: 4 frames (leg swing + slight body bob). Swim: 2 frames (body low in water with ripple).

## Species looks (original designs)

- Elephant: big rounded cool-grey body, large ear, curled trunk, small ivory tusk.
- Lion: warm tawny body; males have a soft darker mane ring; tufted tail.
- Zebra: white body with soft dark stripes (blended, not vector-crisp), dark mane strip.
- Giraffe: tall neck, warm cream with soft rounded orange-brown patches, small ossicones.
- Penguin: upright, dark slate back, white belly, small orange beak and feet. Eats by hunching over and pecking, beak tip on the ground.
- Hippo: mauve-grey barrel body, pink belly and muzzle, eye bumps and nostril mound on top, stubby legs. Swims with only eyes, ears and back showing.
- Kangaroo: warm red-tan, cream belly, long ears, big hind feet and a thick tail resting on the ground. Walks by hopping (crouch, push off, airborne, land).
- Flamingo: pink with a deeper pink wing and black flight feathers, bent black-tipped beak; stands on one leg, feeds head-down, sleeps with its head tucked. Chicks are grey. Swim = wading.
- Polar bear: warm cream (so it reads against cool snow), long neck, small round ears, black nose.

## Guests and staff
- Guests: 8 looks (shirt color, hair, skin tone, one with a hat, one kid-sized).
- Keeper: olive-green uniform, wide-brim hat. Maintenance: blue overalls, cap.
