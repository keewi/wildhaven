import SwiftUI
import WildArt
import WildCore

// MARK: - The guided lesson (First steps)

/// Something on screen a lesson step points at, besides the build dock.
enum LessonControl: Equatable { case fastSpeed, goalsButton }

/// Where the lesson's pulsing highlight goes right now.
enum LessonTarget: Equatable {
    case category(BuildCategory)
    case paletteItem(String)
    case control(LessonControl)
}

struct LessonStep {
    let title: String
    let body: String
    /// What to pick from the build dock, if anything.
    var tool: Tool? = nil
    /// Shown once that tool is in hand: where to click on the map.
    var holding: String? = nil
    var control: LessonControl? = nil
    /// Where "Show me" (and the start of the step) moves the camera.
    var focus: ((GameWorld) -> TilePos?)? = nil
    /// Read-only steps move on with a Next button.
    var info = false
    var done: (HUDEnv) -> Bool = { _ in false }
}

enum Lesson {
    static func isActive(_ w: GameWorld) -> Bool {
        guard let i = w.progress.lessonStep else { return false }
        return i >= 0 && i < steps.count
    }

    static func current(_ w: GameWorld) -> LessonStep? {
        guard let i = w.progress.lessonStep, i >= 0, i < steps.count else { return nil }
        return steps[i]
    }

    /// Where the highlight goes for the current step.
    static func target(_ env: HUDEnv) -> LessonTarget? {
        guard let step = current(env.world) else { return nil }
        if let c = step.control { return .control(c) }
        guard let tool = step.tool, env.session.tool != tool else { return nil }
        let cat = BuildCategory.of(tool)
        if env.ui.category == cat, let id = paletteId(tool) { return .paletteItem(id) }
        return .category(cat)
    }

    static func paletteId(_ tool: Tool) -> String? {
        switch tool {
        case .terrain(let t): return "t-\(t.rawValue)"
        case .path: return "path"
        case .fence(let f): return "f-\(f.rawValue)"
        case .object(let id): return "o-\(id)"
        case .animal(let id): return "a-\(id)"
        case .staff(let r): return "s-\(r.rawValue)"
        default: return nil
        }
    }

    static func advance(_ w: GameWorld) {
        guard let i = w.progress.lessonStep else { return }
        w.progress.lessonStep = i + 1 < steps.count ? i + 1 : nil
    }

    // MARK: Places on the First steps map

    /// The zebras' enclosure: the starter enclosure (or wherever the zebras live).
    static func zebraHome(_ w: GameWorld) -> Enclosure? {
        if let id = w.animals.values.first(where: { $0.speciesId == "zebra" })?.enclosureId, let e = w.enclosures[id] { return e }
        return w.enclosures.values.min { $0.id < $1.id }
    }

    static func centre(_ e: Enclosure?) -> TilePos? {
        guard let e, !e.tiles.isEmpty else { return nil }
        let x = e.tiles.map(\.x).reduce(0, +) / e.tiles.count, y = e.tiles.map(\.y).reduce(0, +) / e.tiles.count
        return TilePos(x, y)
    }

    /// Open grass across the entrance path from the starter enclosure: room for the penguins.
    static func newSite(_ w: GameWorld) -> TilePos { TilePos(w.width / 2 - 5, w.height - 8) }

    /// The penguin enclosure: any enclosure other than the zebras' (the newest).
    static func penguinHome(_ w: GameWorld) -> Enclosure? {
        let z = zebraHome(w)?.id
        return w.enclosures.values.filter { $0.id != z }.max { $0.id < $1.id }
    }

    static func has(_ w: GameWorld, _ e: Enclosure?, _ defId: String) -> Bool {
        guard let e else { return false }
        return e.tiles.contains { w.object(at: $0)?.defId == defId }
    }

    static func count(_ w: GameWorld, _ species: String) -> Int {
        w.animals.values.filter { $0.speciesId == species && $0.state != .escaped }.count
    }

    static func anyObject(_ w: GameWorld, _ cats: Set<ObjectCategory>) -> Bool {
        w.objects.values.contains { $0.def.map { cats.contains($0.category) } ?? false }
    }

    static func share(_ w: GameWorld, _ e: Enclosure?, _ t: Terrain) -> Double {
        guard let e, !e.tiles.isEmpty else { return 0 }
        return Double(e.tiles.filter { w.terrain(at: $0) == t }.count) / Double(e.tiles.count)
    }

    // MARK: Steps

    static let steps: [LessonStep] = [
        LessonStep(title: "Welcome to Wildhaven",
                   body: "This lesson walks you through building your first zoo, one step at a time. To look around, right-drag or two-finger scroll the map, or use W A S D. Pinch, ⌘-scroll or use the mouse wheel to zoom.",
                   info: true),
        LessonStep(title: "Meet your enclosure",
                   body: "This fenced savanna is your first enclosure. With the Select tool, click anywhere inside it to see what's in it and what its animals will need.",
                   tool: .select,
                   focus: { centre(zebraHome($0)) },
                   done: { env in
                       if case .enclosure = env.session.selection { return true }
                       return false
                   }),
        LessonStep(title: "Food first",
                   body: "Zebras eat hay. Open Care and pick the hay rack, then click a tile inside the enclosure to place it.",
                   tool: .object("hayRack"), holding: "Click a tile inside the savanna enclosure.",
                   focus: { centre(zebraHome($0)) },
                   done: { env in has(env.world, zebraHome(env.world), "hayRack") }),
        LessonStep(title: "Fresh water",
                   body: "Every animal needs a drink. Place a water trough in the same enclosure.",
                   tool: .object("waterTrough"), holding: "Click another tile inside the enclosure.",
                   focus: { centre(zebraHome($0)) },
                   done: { env in has(env.world, zebraHome(env.world), "waterTrough") }),
        LessonStep(title: "Adopt some zebras",
                   body: "Zebras like company, so adopt at least three. Open Animals, pick the zebra and click inside the enclosure once for each zebra.",
                   tool: .animal("zebra"), holding: "Click inside the enclosure, three times in all.",
                   focus: { centre(zebraHome($0)) },
                   done: { env in count(env.world, "zebra") >= 3 }),
        LessonStep(title: "Hire a zookeeper",
                   body: "A keeper refills the hay rack and cleans up after the animals. Open Staff and pick the zookeeper, then click a path to place them.",
                   tool: .staff(.keeper), holding: "Click any path tile.",
                   done: { env in env.world.staff.values.contains { $0.role == .keeper } }),
        LessonStep(title: "Speed up time",
                   body: "Days pass faster at higher speeds. Click 2× or press 2. Space pauses and resumes, and 1 goes back to normal speed.",
                   control: .fastSpeed,
                   done: { env in env.session.speed == .fast || env.session.speed == .fastest }),
        LessonStep(title: "Feed your guests",
                   body: "Guests are arriving, and they get hungry. Open Buildings and place a snack stand right beside a path, where they'll walk past it.",
                   tool: .object("snackStand"), holding: "Click a grass tile right next to a path.",
                   focus: { TilePos($0.width / 2 - 2, $0.height - 6) },
                   done: { env in anyObject(env.world, [.foodStand]) }),
        LessonStep(title: "Something to drink",
                   body: "Add a drink stand too. Stands earn money every time a guest buys something. You can set their prices later by clicking them.",
                   tool: .object("drinkStand"), holding: "Click a grass tile next to a path.",
                   focus: { TilePos($0.width / 2 - 2, $0.height - 6) },
                   done: { env in anyObject(env.world, [.drinkStand]) }),
        LessonStep(title: "A place to sit",
                   body: "Tired guests go home early. Open Paths and place a bench on a path. Press R to turn it before you click.",
                   tool: .object("bench"), holding: "Click a path tile.",
                   done: { env in anyObject(env.world, [.bench]) }),
        LessonStep(title: "Keep it tidy",
                   body: "Guests drop litter when there's nowhere to put it. Place a trash can on a path, near the stands.",
                   tool: .object("trashCan"), holding: "Click a path tile near the stands.",
                   done: { env in anyObject(env.world, [.trashCan]) }),
        LessonStep(title: "Hire a maintenance worker",
                   body: "Maintenance workers empty the trash, sweep up litter and repair worn fences. Hire one from Staff.",
                   tool: .staff(.maintenance), holding: "Click any path tile.",
                   done: { env in env.world.staff.values.contains { $0.role == .maintenance } }),
        LessonStep(title: "Build a new enclosure",
                   body: "Time for penguins! Open Fences and pick the wooden fence. Drag along the ground to draw a straight line of fence. Draw four lines to close a box about 6 × 6 tiles on the grass, across the path from the zebras.",
                   tool: .fence(.wood), holding: "Drag four straight lines that join up into a closed box.",
                   focus: { newSite($0) },
                   done: { env in env.world.enclosures.count >= 2 }),
        LessonStep(title: "Make it icy",
                   body: "Penguins love snow and water. Open Terrain, pick snow and drag across about half of the new enclosure. Then paint a small pool of water in it too.",
                   tool: .terrain(.snow), holding: "Drag a rectangle inside the new enclosure. Then come back for water.",
                   focus: { centre(penguinHome($0)) ?? newSite($0) },
                   done: { env in
                       let e = penguinHome(env.world)
                       return share(env.world, e, .snow) >= 0.25 && share(env.world, e, .water) >= 0.08
                   }),
        LessonStep(title: "Fish for penguins",
                   body: "Penguins eat fish. Place a fish bucket in the new enclosure. The pool you painted is their drinking water.",
                   tool: .object("fishBucket"), holding: "Click a snowy tile in the new enclosure.",
                   focus: { centre(penguinHome($0)) ?? newSite($0) },
                   done: { env in has(env.world, penguinHome(env.world), "fishBucket") }),
        LessonStep(title: "Adopt penguins",
                   body: "Penguins live in big groups. Adopt at least four into the new enclosure.",
                   tool: .animal("penguin"), holding: "Click inside the new enclosure, four times in all.",
                   focus: { centre(penguinHome($0)) ?? newSite($0) },
                   done: { env in count(env.world, "penguin") >= 4 }),
        LessonStep(title: "Check on an animal",
                   body: "Click any animal to see how it's doing. Status shows its needs and whether it's ready for a baby. Likes shows the terrain, toys and things it loves.",
                   tool: .select,
                   focus: { centre(zebraHome($0)) },
                   done: { env in
                       if case .animal = env.session.selection { return true }
                       return false
                   }),
        LessonStep(title: "Your goals",
                   body: "Each scenario has bronze, silver and gold goals. Click the flag in the top bar or press G to see them.",
                   control: .goalsButton,
                   done: { env in env.ui.panel == .goals }),
        LessonStep(title: "You're ready!",
                   body: "Finish the bronze goals to win a medal, then go for silver and gold. Keep an eye on Messages (M) for problems. Finances (F) shows money in and out, and Staff (T) shows your team. Press H any time for all the controls.",
                   info: true),
    ]
}

// MARK: - Lesson card

struct LessonCard: View {
    let env: HUDEnv
    @State private var confirmSkip = false

    var body: some View {
        let w = env.world
        if let i = w.progress.lessonStep, let step = Lesson.current(w) {
            let holding = step.tool != nil && step.tool != .select && env.session.tool == step.tool
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "graduationcap.fill").font(.system(size: 11)).foregroundStyle(Theme.sun)
                    Text("Lesson").hudText(11, weight: .bold).foregroundStyle(Theme.inkSoft)
                    Text("Step \(i + 1) of \(Lesson.steps.count)").hudText(10.5).foregroundStyle(Theme.inkFaint).monospacedDigit()
                    Spacer()
                    Button("Skip lesson") { confirmSkip = true }
                        .buttonStyle(.hud(.ghost))
                        .confirmationDialog("Skip the rest of the lesson?", isPresented: $confirmSkip) {
                            Button("Skip lesson") { w.progress.lessonStep = nil }
                        } message: {
                            Text("You can keep playing First steps on your own. The lesson won't come back in this zoo.")
                        }
                }
                MeterBar(value: Double(i) / Double(Lesson.steps.count - 1), color: Theme.sun, height: 4)
                Text(step.title).hudText(15, weight: .heavy)
                Text(step.body).hudText(12).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if holding, let h = step.holding {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: "hand.point.up.left.fill").font(.system(size: 11)).foregroundStyle(Theme.leafDark)
                        Text(h).hudText(12, weight: .semibold).foregroundStyle(Theme.leafDark)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Theme.leafLight.opacity(0.55)))
                }
                HStack(spacing: 8) {
                    if step.info {
                        Button(i + 1 == Lesson.steps.count ? "Finish lesson" : "Next") { Lesson.advance(w) }
                            .buttonStyle(.hud(.primary))
                    } else if step.tool != nil || step.focus != nil {
                        Button { showMe(step) } label: { Label("Show me", systemImage: "scope") }
                            .buttonStyle(.hud(.ghost))
                            .help("Move the camera there and open the right menu")
                    }
                    Spacer()
                }
            }
            .padding(12)
            .frame(width: 330)
            .paintedPanel(radius: 16)
        }
    }

    private func showMe(_ step: LessonStep) {
        if let f = step.focus?(env.world) { env.session.cameraFocusRequest = f }
        if let tool = step.tool {
            let cat = BuildCategory.of(tool)
            if cat.directTool != nil { env.session.tool = tool; env.ui.category = nil } else { env.ui.category = cat }
        }
    }
}

/// Moves the lesson on when its step is done, and points the camera at each new step.
struct LessonProgress: Equatable {
    var step: Int?
    var done: Bool

    init(_ env: HUDEnv) {
        step = env.world.progress.lessonStep
        done = Lesson.current(env.world).map { !$0.info && $0.done(env) } ?? false
    }
}

// MARK: - Highlight

/// A pulsing ring (and a bobbing arrow) that says "click here".
struct LessonPulse: ViewModifier {
    let on: Bool
    var radius: CGFloat = 12
    var arrow = true
    @State private var phase = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if on {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(Theme.sun, lineWidth: phase ? 3 : 1.5)
                        .padding(phase ? -4 : -1)
                        .opacity(phase ? 0.55 : 1)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .top) {
                if on && arrow {
                    Image(systemName: "arrowtriangle.down.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.sun)
                        .shadow(color: Theme.outline.opacity(0.3), radius: 1, y: 1)
                        .offset(y: phase ? -20 : -14)
                        .allowsHitTesting(false)
                }
            }
            .onAppear { start() }
            .onChange(of: on) { _, _ in start() }
    }

    private func start() {
        phase = false
        guard on else { return }
        withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { phase = true }
    }
}

extension View {
    func lessonPulse(_ on: Bool, radius: CGFloat = 12, arrow: Bool = true) -> some View {
        modifier(LessonPulse(on: on, radius: radius, arrow: arrow))
    }
}
