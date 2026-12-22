import SpriteKit
import TikoCore

/// Draws a country world.
///
/// Every position, depth treatment, hit region and idle offset comes from
/// `:diorama-core`. This file owns nodes, textures and touches — nothing that
/// decides where a thing goes, because that has to be identical here and on
/// Android.
final class CountryWorldScene: SKScene {
    private let world: Scene
    private let assets: CountryWorldAssets
    // Kotlin default arguments do not survive into Swift, so the camera's
    // tunables are spelled out here rather than defaulted.
    private let camera_: SceneCamera

    /// One node per element, and one container per layer, so a layer can be
    /// moved as a whole.
    private var layerNodes: [String: SKNode] = [:]
    private var elementNodes: [String: SKSpriteNode] = [:]
    /// The last placement of everything on screen, so sway and bob can read an
    /// element's behaviour without matching an id back to the authored scene —
    /// which a lap's copy would fail.
    private var sources: [String: PlacedElement] = [:]
    /// What each element is made of, kept so a lap coming into view can be
    /// given a node without rebuilding the world.
    private var prototypes: [String: Prototype] = [:]

    private struct Prototype {
        let texture: SKTexture
        let container: SKNode
    }

    private var lastUpdate: TimeInterval = 0
    private var elapsed: Double = 0
    private var dragAnchor: CGPoint?
    /// The painted ground behind the layers, resized with the scene.
    private var backdrop: SKSpriteNode?
    private var dragSamples: [(time: TimeInterval, x: CGFloat)] = []

    var reduceMotion: Bool = false
    var onSelect: ((PlacedElement) -> Void)?

    init(world: Scene, assets: CountryWorldAssets, size: CGSize) {
        self.world = world
        self.assets = assets
        // Kotlin default arguments do not survive into Swift, so the camera's
        // tunables are spelled out here rather than defaulted.
        self.camera_ = SceneCamera(
            worldWidths: world.worldWidths,
            settings: CameraSettings(
                decelerationPerSecond: 3.4,
                restingSpeed: 0.0005,
                overscroll: 0.12,
                settleRate: 9.0,
                focusRate: 5.5
            ),
            endless: world.endless
        )
        super.init(size: size)
        scaleMode = .resizeFill
        backgroundColor = SKColor(red: 0.53, green: 0.78, blue: 0.94, alpha: 1)
        camera_.resize(worldWidths: world.worldWidths)
        camera_.jump(to: camera_.minPosition)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func didMove(to view: SKView) {
        guard layerNodes.isEmpty else { return }
        build()
        layout()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        guard !layerNodes.isEmpty else { return }
        // Turning the iPad moves the horizon, and a backdrop sized for the old
        // screen would leave a strip of sky along the bottom.
        if let backdrop, let spec = world.backdrop {
            backdrop.size = CGSize(width: size.width * 3, height: size.height)
            backdrop.position = backdropPosition(for: spec)
        }
        layout()
    }

    // MARK: - Building

    /// Sky above the horizon, ground below it, behind every layer.
    ///
    /// Bands are slices with transparency above them, and they end somewhere —
    /// so on a tall screen the art runs out and whatever is behind shows
    /// through. Without this a savannah appears to have a lake in front of it.
    ///
    /// The colours are declared in the scene rather than read from the art. An
    /// earlier version sampled the bottom edge of the lowest band, on the
    /// assumption that the bottom of a band is ground; in the first Zimbabwe
    /// art it was that band's own sky, and the lower half of the world came out
    /// blue. The art cannot be asked what it means.
    private func addBackdrop() {
        guard let spec = world.backdrop else { return }
        if let sky = spec.skyColour {
            backgroundColor = SKColor(
                red: CGFloat(sky.red), green: CGFloat(sky.green), blue: CGFloat(sky.blue), alpha: 1
            )
        }
        guard let ground = spec.groundColour else { return }
        let node = SKSpriteNode(
            color: SKColor(
                red: CGFloat(ground.red), green: CGFloat(ground.green), blue: CGFloat(ground.blue), alpha: 1
            ),
            size: CGSize(width: size.width * 3, height: size.height)
        )
        // Anchored at its own top edge and placed on the horizon, so it fills
        // everything below it and nothing above.
        node.anchorPoint = CGPoint(x: 0.5, y: 1)
        node.position = backdropPosition(for: spec)
        // Behind every layer: layer containers start at zero and climb.
        node.zPosition = -1000
        addChild(node)
        backdrop = node
    }

    /// The engine measures y downward from the top; SpriteKit upward from the
    /// bottom.
    private func backdropPosition(for spec: SceneBackdrop) -> CGPoint {
        CGPoint(x: size.width / 2, y: size.height * (1 - CGFloat(spec.horizonFraction)))
    }

    private func build() {
        addBackdrop()
        // Deepest first, so SpriteKit's own draw order matches the scene's.
        for (index, layer) in world.layers.enumerated() {
            let container = SKNode()
            container.zPosition = CGFloat(index) * 100
            addChild(container)
            layerNodes[layer.id] = container

            for element in layer.elements.flatMap({
                SceneLayout.shared.expand(element: $0, endless: world.endless)
            }) {
                guard let texture = assets.texture(named: element.asset) else { continue }
                prototypes[element.id] = Prototype(texture: texture, container: container)
            }
        }
    }

    /// The node for a placement, made on the spot if this lap has not been seen.
    ///
    /// An endless world cannot build every copy up front — there is no last
    /// one — so nodes appear as laps come into view and are dropped as they
    /// leave. What is on screen is bounded, so the node count is too.
    private func node(for placed: PlacedElement) -> SKSpriteNode? {
        if let existing = elementNodes[placed.id] { return existing }
        guard let prototype = prototypes[CountryWorldScene.authoredId(of: placed.id)] else { return nil }

        let node = SKSpriteNode(texture: prototype.texture)
        node.anchorPoint = CGPoint(x: CGFloat(placed.anchorX), y: 1 - CGFloat(placed.anchorY))
        node.zPosition = CGFloat(placed.z)
        node.xScale = placed.flipX ? -1 : 1

        // Atmospheric perspective. Colour is cheaper than a filter and reads the
        // same at this strength, and a per-frame CIFilter on nine layers is
        // exactly the cost the brief rules out.
        node.colorBlendFactor = CGFloat(placed.haze)
        node.color = SKColor(red: 0.72, green: 0.84, blue: 0.93, alpha: 1)
        node.alpha = 1

        prototype.container.addChild(node)
        elementNodes[placed.id] = node
        return node
    }

    /// A lap's copy is `luzzu~3`; the artwork it is made from is `luzzu`.
    static func authoredId(of id: String) -> String {
        guard let cut = id.range(of: "~", options: .backwards) else { return id }
        return String(id[..<cut.lowerBound])
    }

    // MARK: - Laying out

    private func layout() {
        let viewport = Viewport(width: Double(size.width), height: Double(size.height))
        var live: Set<String> = []

        for layer in world.layers {
            let placed = SceneLayout.shared.place(
                layer: layer,
                camera: camera_,
                viewport: viewport,
                worldWidths: world.worldWidths,
                endless: world.endless
            )
            for element in placed {
                live.insert(element.id)
                sources[element.id] = element
                guard let node = node(for: element), let texture = node.texture else { continue }

                let height = CGFloat(element.height)
                let aspect = texture.size().width / max(texture.size().height, 1)
                node.size = CGSize(width: height * aspect, height: height)

                // The engine measures y downward from the top; SpriteKit
                // measures it upward from the bottom.
                node.position = CGPoint(
                    x: CGFloat(element.x),
                    y: size.height - CGFloat(element.y) + idleOffset(for: element.id)
                )
            }
        }

        guard world.endless else { return }
        for (id, node) in elementNodes where !live.contains(id) {
            node.removeFromParent()
            elementNodes[id] = nil
            sources[id] = nil
        }
    }

    private func idleOffset(for id: String) -> CGFloat {
        guard let source = sources[id], source.behaviour != .none else { return 0 }
        let value = IdleMotion.shared.valueRespectingMotionPreference(
            behaviour: source.behaviour,
            id: id,
            seconds: elapsed,
            reduceMotion: reduceMotion
        )
        // Bob and breathe are vertical; sway and drift are handled by the node.
        switch source.behaviour {
        case .bob, .breathe: return CGFloat(value) * size.height
        default: return 0
        }
    }

    // MARK: - Frame

    override func update(_ currentTime: TimeInterval) {
        let delta = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 1.0 / 20.0)
        lastUpdate = currentTime
        elapsed += delta

        _ = camera_.advance(seconds: delta)
        layout()
        applySway()
    }

    private func applySway() {
        guard !reduceMotion else { return }
        for (id, node) in elementNodes {
            guard let source = sources[id], source.behaviour == .sway else { continue }
            let value = IdleMotion.shared.value(behaviour: .sway, id: id, seconds: elapsed)
            node.zRotation = CGFloat(value) * 0.35
        }
    }

    // MARK: - Touch

    #if os(iOS)
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        dragAnchor = touch.location(in: self)
        dragSamples = [(touch.timestamp, touch.location(in: self).x)]
        camera_.beginDrag()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let anchor = dragAnchor else { return }
        let point = touch.location(in: self)
        camera_.drag(deltaX: Double((point.x - anchor.x) / size.width))
        dragAnchor = point
        dragSamples.append((touch.timestamp, point.x))
        if dragSamples.count > 6 { dragSamples.removeFirst() }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let travelled = abs(touch.location(in: self).x - (dragSamples.first?.x ?? 0))
        camera_.endDrag(velocityX: flickVelocity(endingAt: touch))
        dragAnchor = nil

        // A tap is a drag that went nowhere. Anything further was exploring,
        // and must not also select whatever happened to be under the finger.
        if travelled < 12 { select(at: touch.location(in: self)) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        camera_.endDrag(velocityX: 0)
        dragAnchor = nil
    }

    private func flickVelocity(endingAt touch: UITouch) -> Double {
        guard let first = dragSamples.first else { return 0 }
        let seconds = touch.timestamp - first.time
        guard seconds > 0.008 else { return 0 }
        return Double((touch.location(in: self).x - first.x) / size.width) / seconds
    }
    #endif

    /// The layer a placement came from, laps and repeats included.
    private func layer(owning placedId: String) -> SceneLayer? {
        let authored = CountryWorldScene.authoredId(of: placedId)
        // A repeat is `ledge#2`, a lap is `ledge~3`, and both can be stacked.
        let root = authored.split(separator: "#").first.map(String.init) ?? authored
        return world.layers.first { $0.elements.contains { $0.id == root } }
    }

    private func select(at point: CGPoint) {
        let viewport = Viewport(width: Double(size.width), height: Double(size.height))
        let placed = world.layers.map { layer in
            SceneLayout.shared.place(
                layer: layer,
                camera: camera_,
                viewport: viewport,
                worldWidths: world.worldWidths,
                endless: world.endless
            )
        }
        let hit = SceneHitTesting.shared.hit(
            point: Point(x: Double(point.x), y: Double(size.height - point.y)),
            layers: placed,
            viewport: viewport
        )
        guard let hit, let node = elementNodes[hit] else { return }
        guard let element = placed.flatMap({ $0 }).first(where: { $0.id == hit }) else { return }

        node.removeAction(forKey: "select")
        node.run(
            .sequence([.scale(to: 1.05, duration: 0.14), .scale(to: 1.0, duration: 0.2)]),
            withKey: "select"
        )
        // Centre the copy that was actually tapped, not the one on lap zero.
        // Working from where it already is on screen is what makes that fall
        // out for free: the copy is visible, so the distance to the middle is
        // known, and dividing by the layer's parallax turns it into camera
        // travel.
        if let layer = layer(owning: hit), layer.parallax > 0 {
            let fromCentre = element.x - Double(size.width) / 2
            camera_.focus(on: camera_.position + fromCentre / (layer.parallax * Double(size.width)))
        }
        onSelect?(element)
    }

    /// Put the camera on a named element — the entry point a globe transition
    /// would use to arrive somewhere in particular.
    func focus(elementId: String) {
        guard let element = world.element(id: elementId),
              let layer = world.layer(ofElement: elementId) else { return }
        camera_.focus(on: SceneLayout.shared.cameraPositionCentring(
            element: element, layer: layer, camera: camera_, worldWidths: world.worldWidths
        ))
    }
}
