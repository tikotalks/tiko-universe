package mt.sil.dioramacore

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class SceneLayoutTest {

    private val phone = Viewport(width = 844.0, height = 390.0)
    private val pad = Viewport(width = 1194.0, height = 834.0)

    private fun scene(worldWidths: Double = 5.0) = Scene(
        id = "test",
        worldWidths = worldWidths,
        layers = listOf(
            SceneLayer(
                id = "sky", depth = 0.02, parallax = 0.02,
                elements = listOf(element("sky", x = 0.5, y = 0.5, height = 1.0)),
            ),
            SceneLayer(
                id = "world", depth = 0.55, parallax = 0.55,
                elements = listOf(element("terrace", x = 0.4, y = 0.8, height = 0.6)),
            ),
            SceneLayer(
                id = "foreground", depth = 1.2, parallax = 1.10,
                elements = listOf(element("plants", x = 0.5, y = 1.0, height = 0.5)),
            ),
        ),
    )

    private fun element(id: String, x: Double, y: Double, height: Double) = SceneElement(
        id = id, asset = id, x = x, y = y, height = height,
    )

    @Test
    fun `an element's height is a fraction of the viewport, not of the image`() {
        val scene = scene()
        val camera = SceneCamera(scene.worldWidths)
        val placed = SceneLayout.place(scene.layers[1], camera, pad, scene.worldWidths).first()
        assertEquals(0.6 * pad.height, placed.height, 0.001)
    }

    @Test
    fun `the same authored scene composes on any aspect ratio`() {
        val scene = scene()
        val camera = SceneCamera(scene.worldWidths)

        val onPhone = SceneLayout.place(scene.layers[1], camera, phone, scene.worldWidths).first()
        val onPad = SceneLayout.place(scene.layers[1], camera, pad, scene.worldWidths).first()

        // Heights scale with the viewport rather than being stretched to it.
        assertEquals(0.6, onPhone.height / phone.height, 0.001)
        assertEquals(0.6, onPad.height / pad.height, 0.001)
        // And the vertical placement is the same fraction down the screen.
        assertEquals(onPhone.y / phone.height, onPad.y / pad.height, 0.001)
    }

    @Test
    fun `layers separate as the camera moves`() {
        val scene = scene()
        val camera = SceneCamera(scene.worldWidths)
        camera.jump(to = 0.5)

        val before = scene.layers.map {
            SceneLayout.place(it, camera, pad, scene.worldWidths).first().x
        }
        camera.jump(to = 2.5)
        val after = scene.layers.map {
            SceneLayout.place(it, camera, pad, scene.worldWidths).first().x
        }

        val moved = before.zip(after).map { (b, a) -> kotlin.math.abs(a - b) }
        assertTrue(moved[0] < moved[1], "the sky must move least")
        assertTrue(moved[1] < moved[2], "and the foreground most — visible depth, not decoration")
        assertTrue(moved[2] > moved[0] * 10, "the spread has to be obvious, not subtle")
    }

    @Test
    fun `depth treatment comes from the layer, so a layer stays coherent`() {
        val scene = scene()
        val camera = SceneCamera(scene.worldWidths)
        val sky = SceneLayout.place(scene.layers[0], camera, pad, scene.worldWidths).first()
        val near = SceneLayout.place(scene.layers[2], camera, pad, scene.worldWidths).first()

        assertTrue(sky.haze > near.haze)
        assertTrue(sky.saturation < near.saturation)
        assertTrue(sky.blur > near.blur)
    }

    @Test
    fun `every layer covers its own travel, so nothing is stranded off-screen`() {
        val scene = scene(worldWidths = 5.0)
        // A sky that barely moves needs barely more than one screen; a
        // foreground that outruns the camera needs more than the world is wide.
        assertEquals(1.08, SceneLayout.layerSpan(scene.layers[0], 5.0), 0.001)
        assertEquals(5.4, SceneLayout.layerSpan(scene.layers[2], 5.0), 0.001)
    }

    @Test
    fun `an element authored at either end reaches either edge, on every layer`() {
        val scene = scene(worldWidths = 5.0)
        for (layer in scene.layers) {
            val first = layer.copy(elements = listOf(element("a", x = 0.0, y = 0.5, height = 0.5)))
            val last = layer.copy(elements = listOf(element("b", x = 1.0, y = 0.5, height = 0.5)))

            val camera = SceneCamera(scene.worldWidths)
            camera.jump(to = camera.minPosition)
            assertEquals(
                0.0,
                SceneLayout.place(first, camera, pad, scene.worldWidths).first().x,
                0.001,
                "layer ${layer.id}: the start of the scene must be at the left edge",
            )

            camera.jump(to = camera.maxPosition)
            assertEquals(
                pad.width,
                SceneLayout.place(last, camera, pad, scene.worldWidths).first().x,
                0.001,
                "layer ${layer.id}: the end of the scene must reach the right edge",
            )
        }
    }

    @Test
    fun `focusing accounts for the layer, not just the world`() {
        val scene = scene(worldWidths = 5.0)
        val camera = SceneCamera(scene.worldWidths)
        val terrace = scene.element("terrace")!!
        val layer = scene.layer(ofElement = "terrace")!!

        val target = SceneLayout.cameraPositionCentring(terrace, layer, camera, scene.worldWidths)
        camera.jump(to = target)

        val placed = SceneLayout.place(layer, camera, pad, scene.worldWidths).first()
        assertEquals(pad.width / 2.0, placed.x, 1.0, "the focused element should be centred")
    }

    @Test
    fun `the scene can find an element and its layer`() {
        val scene = scene()
        assertEquals("terrace", scene.element("terrace")?.id)
        assertEquals("world", scene.layer(ofElement = "terrace")?.id)
        assertNull(scene.element("nothing"))
    }
}

class SceneHitTestingTest {

    private val viewport = Viewport(width = 1194.0, height = 834.0)

    private fun placed(
        id: String,
        x: Double,
        y: Double,
        height: Double,
        interactive: Boolean = true,
        padding: Double = 0.0,
    ) = PlacedElement(
        id = id, asset = id, x = x, y = y, height = height,
        anchorX = 0.5, anchorY = 1.0, flipX = false, z = 0.0,
        kind = SceneElementKind.LANDMARK, interactive = interactive, hitPadding = padding,
        behaviour = SceneBehaviour.NONE, ref = null,
        haze = 0.0, saturation = 1.0, contrast = 1.0, blur = 0.0, shadow = 0.0,
    )

    @Test
    fun `a tap on a landmark finds it`() {
        val rotunda = placed("rotunda", x = 600.0, y = 500.0, height = 300.0)

        val hit = SceneHitTesting.hit(Point(600.0, 400.0), listOf(listOf(rotunda)), viewport)
        assertEquals("rotunda", hit)
    }

    @Test
    fun `scenery is not tappable`() {
        val terrace = placed("terrace", x = 600.0, y = 500.0, height = 300.0, interactive = false)

        assertNull(SceneHitTesting.hit(Point(600.0, 400.0), listOf(listOf(terrace)), viewport))
    }

    @Test
    fun `the nearest layer wins, because that is what the child can see`() {
        val behind = placed("rotunda", x = 600.0, y = 500.0, height = 300.0)
        val infront = placed("luzzu", x = 600.0, y = 500.0, height = 200.0)

        val hit = SceneHitTesting.hit(
            Point(600.0, 420.0), listOf(listOf(behind), listOf(infront)), viewport,
        )
        assertEquals("luzzu", hit, "the thing on top is the thing meant")
    }

    @Test
    fun `a small object still has a child-sized target`() {
        // A lizard is a few points tall in the art and must still be tappable.
        val lizard = placed("lizard", x = 400.0, y = 300.0, height = 8.0)
        val bounds = SceneHitTesting.bounds(lizard, viewport)

        val floor = SceneHitTesting.MINIMUM_TARGET * viewport.height
        assertTrue(bounds.height >= floor, "targets must not shrink with the artwork")
        assertTrue(bounds.width >= floor)
    }

    @Test
    fun `authored padding widens a forgiving target further`() {
        val boat = placed("luzzu", x = 400.0, y = 300.0, height = 120.0)
        val tight = SceneHitTesting.bounds(boat, viewport)
        val padded = SceneHitTesting.bounds(
            placed("luzzu", x = 400.0, y = 300.0, height = 120.0, padding = 0.05), viewport,
        )

        assertTrue(padded.width > tight.width)
        assertTrue(padded.height > tight.height)
    }

    @Test
    fun `a miss is a miss`() {
        val rotunda = placed("rotunda", x = 600.0, y = 500.0, height = 300.0)
        assertNull(SceneHitTesting.hit(Point(50.0, 50.0), listOf(listOf(rotunda)), viewport))
    }

    @Test
    fun `overlapping targets resolve to the nearest centre`() {
        val candidates = listOf(
            Rect(0.0, 0.0, 100.0, 100.0),
            Rect(80.0, 0.0, 100.0, 100.0),
        )
        assertEquals(0, SceneHitTesting.nearest(Point(20.0, 50.0), candidates))
        assertEquals(1, SceneHitTesting.nearest(Point(160.0, 50.0), candidates))
        assertNull(SceneHitTesting.nearest(Point(0.0, 0.0), emptyList()))
    }
}

/** Repeating one authored piece across a layer. */
class SceneRepeatTest {

    private fun piece(spacing: Double, alternate: Boolean = false) = SceneElement(
        id = "ledge", asset = "ledge", x = 0.0, y = 1.0, height = 0.5,
        repeatSpacing = spacing, alternateFlip = alternate,
    )

    @Test
    fun `no spacing places the piece once`() {
        assertEquals(1, SceneLayout.expand(piece(0.0)).size)
    }

    @Test
    fun `a repeated piece covers the whole layer`() {
        val copies = SceneLayout.expand(piece(0.25))
        assertTrue(copies.size >= 5, "0…1 at 0.25 needs five, plus one past the end")
        assertEquals(0.0, copies.first().x, 0.0001)
        assertTrue(copies.last().x >= 1.0, "the last copy must reach past the end")
    }

    @Test
    fun `every copy keeps a distinct id, so it can be tapped and animated`() {
        val ids = SceneLayout.expand(piece(0.2)).map { it.id }
        assertEquals(ids.size, ids.toSet().size)
        assertEquals("ledge", ids.first(), "the first copy keeps the authored id")
    }

    @Test
    fun `alternating the mirror stops a repeat reading as a tile`() {
        val flips = SceneLayout.expand(piece(0.25, alternate = true)).map { it.flipX }
        assertEquals(listOf(false, true, false, true, false, true), flips.take(6))
    }

    @Test
    fun `an authoring slip cannot spawn thousands of nodes`() {
        assertTrue(SceneLayout.expand(piece(0.000001)).size <= SceneLayout.MAX_REPEATS)
    }
}
