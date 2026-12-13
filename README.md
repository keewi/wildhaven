<p align="center"><img src="docs/images/icon.png" width="128" alt="Wildhaven app icon"></p>

<h1 align="center">Wildhaven</h1>

<p align="center">An original isometric zoo-building game for macOS.<br>Build a place where wild things thrive.</p>

<p align="center"><a href="https://github.com/keewi/wildhaven/actions/workflows/tests.yml"><img src="https://github.com/keewi/wildhaven/actions/workflows/tests.yml/badge.svg" alt="Tests"></a></p>

![A Wildhaven zoo: a flamingo pool and a savanna enclosure with zebras, guests lining the paths](docs/images/screenshot.jpg)

Paint the ground, fence in enclosures, adopt animals and keep them happy. Then build paths, food stands
and benches for the guests who come to see them, and hire keepers to look after it all. Happy animals
draw bigger crowds, and bigger crowds pay for a bigger zoo.

Almost everything you see and hear is made in code. Sprites are painted procedurally with Core Graphics,
and the music, ambience and animal calls are synthesized at runtime. A few sprites (the elephant, the acacia
tree and the snack stand) use supplied art made with an image model; see [Supplied art](#supplied-art).

## Features

- **Nine species:** elephant, lion, zebra, giraffe, penguin, hippo, kangaroo, flamingo and polar bear.
  Each has its own terrain, food, social and play needs.
- **Animals with needs.** They get hungry, thirsty, tired, lonely and bored, and they show it.
  Keep them happy and they breed. Babies grow up over time.
- **Guests** who walk the paths, buy food and drinks, sit on benches, drop litter and donate when they
  see happy animals.
- **Staff:** zookeepers feed animals and clean enclosures, and maintenance workers empty bins, sweep
  and repair fences. If fences wear out, animals can escape.
- **A campaign of seven scenarios.** Each has bronze, silver and gold goals. The first one, *First steps*,
  is a guided lesson that teaches the whole game one step at a time.
- **Sandbox mode** for building with no goals.
- **Finances:** admission price, stand sales, salaries, upkeep and a monthly ledger.

## Requirements

- macOS 14 (Sonoma) or later
- Swift 5.10 or later (Xcode 15.3+ or the Command Line Tools)

## Build and run

```bash
git clone https://github.com/keewi/wildhaven.git
cd wildhaven
scripts/bundle.sh          # builds a release app at build/Wildhaven.app
open build/Wildhaven.app
```

For a quick debug run without bundling, use `swift run Wildhaven`.

Saves go to `~/Library/Application Support/Wildhaven/Saves`. The game saves when you quit, and with ⌘S.

## Controls

| Input | Action |
|---|---|
| Click | Select, place or build |
| Drag | Paint terrain and paths, build fences |
| Right-drag, two-finger scroll, or W A S D / arrow keys | Move around the map |
| Mouse wheel, pinch, or ⌘-scroll | Zoom |
| R | Turn the bench in hand |
| B | Bulldoze |
| Esc or ⌃-click | Stop building, close panels |
| Space | Pause or resume |
| 1 2 3 | Normal, fast and fastest speed |
| F G T M | Finances, goals, staff, messages |
| H or ? | Show the controls in game |
| ⌘S | Save |

## Project layout

Wildhaven is a Swift package. SpriteKit draws the map, and SwiftUI draws the interface on top.

| Module | What it does |
|---|---|
| `WildCore` | Data models, catalogs, iso math, pathfinding, the engine, save and load |
| `WildArt` | `SpriteFactory`, which paints every sprite procedurally |
| `WildSim` | Commands, scenarios, clock, enclosures, economy, zoo rating and goals |
| `WildAnimals` | Animal needs, behaviour, breeding and escapes |
| `WildPeople` | Guests and staff |
| `WildRender` | The isometric map: drawing, camera, depth sorting, input, placement previews |
| `WildUI` | The HUD, title screen, panels and the guided lesson |
| `WildAudio` | Synthesized music, ambience, animal calls and sound effects |
| `Wildhaven` | The app, which wires the modules together |
| `IconTool` | Paints the app icon from the game's own sprites |
| `ArtTool` | Exports style references and imports supplied art |

More detail is in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md)
and [docs/ART_DIRECTION.md](docs/ART_DIRECTION.md).

## Tests

```bash
swift test
```

Every module has unit tests. `WildIntegrationTests` runs whole zoos forward in time to check that
the systems work together.

## App icon

The icon is painted from the game's sprites, so it matches the in-game art. To change it, edit
`Sources/IconTool/main.swift`, then run:

```bash
scripts/make-icon.sh
```

This rewrites `Assets/AppIcon.icns`, and the next `scripts/bundle.sh` picks it up.

## Supplied art

Any painted sprite can be replaced by a picture in `Assets/Art`. The game adds its own outline and drop
shadow (for animals and people) or soft edges and a ground shadow (for scenery), so supplied art matches
the rest of the zoo. Sprites without a picture keep their painted look.

1. Export style references: `swift run ArtTool refs build/art-refs`
2. Generate the art with the references, on a flat magenta (`#FF00FF`) background, with no outline or shadow.
3. Import it. This removes the background and sizes it to match the painted sprite:

```bash
swift run ArtTool import elephant.png animal-elephant-stand
swift run ArtTool import walk.png animal-elephant-walk --frames 4   # a strip of 4 frames
swift run ArtTool import tree.png object-acacia
```

4. Compare: `swift run ArtTool compare Assets/Art compare.png animal-elephant-stand object-acacia`

Launch with `-generatedArt NO` to see the painted art everywhere.

## License

Wildhaven is released under the [MIT License](LICENSE).
