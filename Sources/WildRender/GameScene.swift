import SpriteKit
import WildArt
import WildCore

/// The isometric map view. STUB: the Rendering team replaces the internals; keep the public API.
public final class GameScene: SKScene {
    public let engine: GameEngine
    public let session: SessionState
    public let commands: ZooCommandHandler
    private var lastTime: TimeInterval?

    public init(engine: GameEngine, session: SessionState, commands: ZooCommandHandler) {
        self.engine = engine
        self.session = session
        self.commands = commands
        super.init(size: CGSize(width: 1280, height: 800))
        scaleMode = .resizeFill
        backgroundColor = NSColor(calibratedRed: 0.96, green: 0.92, blue: 0.87, alpha: 1)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    public override func update(_ currentTime: TimeInterval) {
        let dt = lastTime.map { currentTime - $0 } ?? 0
        lastTime = currentTime
        engine.tick(realDt: dt)
    }
}
