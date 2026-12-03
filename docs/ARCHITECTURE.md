# Wildhaven architecture

Swift package, macOS 14+, Swift 5 language mode. SpriteKit for the map, SwiftUI for the HUD.

```
WildCore      data models, catalogs, iso math, pathfinding, engine, commands, session state, save/load
WildArt       SpriteFactory: every sprite, procedurally painted        (depends on Core)
WildSim       ZooController (commands), ScenarioFactory, clock, enclosures, fence decay, economy, rating, goals
WildAnimals   animal needs, behaviour, breeding, escapes, enclosure suitability
WildPeople    guests and staff
WildRender    GameScene: iso drawing, camera, depth sorting, input, placement previews   (Core + Art)
WildUI        HUDView, MainMenuView: top bar, build palette, info panels, finances, messages  (Core + Art)
Wildhaven     the app: wires everything together (GameHost in WildhavenApp.swift)
```

## Rules for every module
- **Never edit `Sources/WildCore`** or another team's module. If you need something from Core, write an extension or
  helper inside your own module, and note the request in your final report.
- Keep the public API in your module's stub file exactly as is (names and signatures); add whatever you like behind it.
- All state lives in `GameWorld`; systems mutate it in `update(world:ctx:)`. Rendering and UI only read the world and
  send `ZooCommand`s through `ZooCommandHandler` (implemented by WildSim's `ZooController`).
- Everything runs on the main thread. No concurrency.
- Rates are per game day: multiply by `ctx.dtDays`. Movement/animation uses `ctx.dt` (scaled seconds).
- Run order in the engine: `SimModule.systems()`, then `AnimalsModule.systems()`, then `PeopleModule.systems()`.

## Build and test
- Build: `swift build`. Run the app: `swift run Wildhaven`, or `scripts/bundle.sh` to make `build/Wildhaven.app`.
- Tests: `swift test --filter <Module>Tests`.
