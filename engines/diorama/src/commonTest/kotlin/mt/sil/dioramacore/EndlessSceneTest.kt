package mt.sil.dioramacore

import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * An endless world has no ends: it is not a wide world with the edges hidden,
 * it is a world that repeats. These are the properties that make that true —
 * nothing stops you, nothing runs out, and the join is nowhere to be found.
 */
class EndlessSceneTest {

    private val viewport = Viewport(width = 1000.0, height = 600.0)

    private fun band(id: String, parallax: Double, spacing: Double = 0.0) = SceneLayer(
        id = id, depth = parallax, parallax = parallax,
        elements = listOf(
            SceneElement(id = id, asset = id, x = 0.0, y = 0.6, height = 0.5, repeatSpacing = spacing),
        ),
    )

    private fun camera(endless: Boolean) =
        SceneCamera(worldWidths = 5.0, settings = CameraSettings(), endless = endless)

    @Test
    fun `an endless world never reaches an end`() {
        val camera = camera(endless = true)
        repeat(400) { camera.drag(-0.5) }

        assertTrue(camera.position > 100.0, "there was nothing to stop it")
        camera.advance(1.0)
        assertTrue(camera.position > 100.0, "and nothing pulled it back")
    }

    @Test
    fun `a bounded world still stops`() {
        val camera = camera(endless = false)
        repeat(400) { camera.drag(-0.5) }
        camera.advance(1.0)

        assertTrue(
            camera.position <= camera.maxPosition + 0.001,
            "the elastic end is the whole reason a bounded world feels bounded",
        )
    }

    @Test
    fun `the screen is covered wherever you scroll to`() {
        val layer = band("ground", parallax = 1.0, spacing = 0.2)
        val camera = camera(endless = true)

        // Far enough out that a bounded world would long since have run dry.
        camera.jump(to = 137.4)
        val placed = SceneLayout.place(layer, camera, viewport, worldWidths = 5.0, endless = true)

        assertTrue(placed.isNotEmpty(), "an endless world cannot run out of world")
        val leftmost = placed.minOf { it.x }
        val rightmost = placed.maxOf { it.x }
        assertTrue(leftmost <= 0.0, "something reaches the left edge")
        assertTrue(rightmost >= 0.0, "and something reaches the right")
    }

    @Test
    fun `the cost of scrolling forever stays flat`() {
        val layer = band("ground", parallax = 1.0, spacing = 0.2)
        val near = camera(endless = true).also { it.jump(to = 2.0) }
        val far = camera(endless = true).also { it.jump(to = 900.0) }

        val atStart = SceneLayout.place(layer, near, viewport, 5.0, endless = true).size
        val milesOut = SceneLayout.place(layer, far, viewport, 5.0, endless = true).size

        assertTrue(
            abs(atStart - milesOut) <= 1,
            "placements are per screen, not per distance travelled: $atStart then $milesOut",
        )
        assertTrue(milesOut <= 8, "a handful of copies, not a lap's worth")
    }

    @Test
    fun `every copy on screen is its own thing`() {
        val layer = band("ground", parallax = 1.0, spacing = 0.2)
        val camera = camera(endless = true).also { it.jump(to = 12.3) }

        val ids = SceneLayout.place(layer, camera, viewport, 5.0, endless = true).map { it.id }
        assertEquals(ids.size, ids.toSet().size, "two copies sharing an id would share a node")
    }

    @Test
    fun `repeats are snapped so the lap closes`() {
        // 0.3 does not fit a whole number of times into a lap, so it is nudged
        // to 1/3 — the difference is invisible, the gap it would leave is not.
        assertEquals(1.0 / 3.0, SceneLayout.tilingSpacing(0.3), 1e-9)
        assertEquals(0.25, SceneLayout.tilingSpacing(0.26), 1e-9)

        val spacing = SceneLayout.tilingSpacing(0.3)
        val fits = 1.0 / spacing
        assertTrue(abs(fits - fits.toInt()) < 1e-9, "a lap must hold whole copies")
    }

    @Test
    fun `a repeated band does not double up on the join`() {
        val layer = band("ledge", parallax = 1.0, spacing = 0.25)
        val copies = SceneLayout.expand(layer.elements.first(), endless = true)

        assertEquals(4, copies.size, "four quarters fill the lap exactly once")
        assertTrue(copies.none { it.x >= 1.0 }, "the next lap draws that one")
    }

    @Test
    fun `progress still runs 0 to 1, lap after lap`() {
        val camera = camera(endless = true)
        camera.jump(to = camera.minPosition)
        assertEquals(0.0, camera.progress, 1e-9)

        camera.jump(to = camera.minPosition + 5.0)
        assertEquals(0.0, camera.progress, 1e-9, "one whole lap is back where it started")

        camera.jump(to = camera.minPosition + 7.5)
        assertEquals(0.5, camera.progress, 1e-9, "half a lap on")
    }

    @Test
    fun `a bounded world is untouched by any of this`() {
        val layer = band("ground", parallax = 1.0)
        val camera = camera(endless = false).also { it.jump(to = 2.0) }

        val bounded = SceneLayout.place(layer, camera, viewport, 5.0, endless = false)
        assertEquals(1, bounded.size, "one authored element, one placement, as before")
        assertEquals("ground", bounded.first().id)
    }
}
