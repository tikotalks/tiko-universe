package mt.sil.dioramacore

import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class SceneCameraTest {

    private fun camera(world: Double = 5.0) = SceneCamera(worldWidths = world)

    /** Advance in small steps, as a display link would. */
    private fun SceneCamera.run(seconds: Double, step: Double = 1.0 / 60.0) {
        var elapsed = 0.0
        while (elapsed < seconds) {
            advance(step)
            elapsed += step
        }
    }

    @Test
    fun `a world wider than the screen can be explored between bounds`() {
        val camera = camera(world = 5.0)
        assertEquals(0.5, camera.minPosition)
        assertEquals(4.5, camera.maxPosition)
    }

    @Test
    fun `a world no wider than the screen cannot be explored at all`() {
        val camera = camera(world = 1.0)
        assertEquals(camera.minPosition, camera.maxPosition)
        camera.beginDrag()
        camera.drag(-2.0)
        camera.endDrag(0.0)
        camera.run(2.0)
        assertEquals(0.5, camera.position, 0.001)
    }

    @Test
    fun `dragging left moves the camera right`() {
        val camera = camera()
        camera.jump(to = 2.0)
        camera.beginDrag()
        camera.drag(-0.5)
        assertEquals(2.5, camera.position, 0.0001)
    }

    @Test
    fun `a flick carries on and then settles`() {
        val camera = camera()
        camera.jump(to = 2.0)
        camera.beginDrag()
        camera.endDrag(velocityX = -1.5)

        camera.advance(1.0 / 60.0)
        assertTrue(camera.position > 2.0, "the flick should carry the camera on")

        camera.run(5.0)
        assertFalse(camera.isMoving, "and then come to rest")
    }

    @Test
    fun `momentum never leaves the world`() {
        val camera = camera()
        camera.jump(to = 4.4)
        camera.beginDrag()
        camera.endDrag(velocityX = -12.0)
        camera.run(6.0)

        assertEquals(camera.maxPosition, camera.position, 0.001)
        assertFalse(camera.isMoving)
    }

    @Test
    fun `the ends resist rather than stop dead`() {
        val camera = camera()
        camera.jump(to = camera.minPosition)
        camera.beginDrag()
        camera.drag(0.4)

        assertTrue(camera.position < camera.minPosition, "it should give a little")
        assertTrue(
            camera.minPosition - camera.position < 0.4,
            "but much less than the finger moved — that is the resistance",
        )
    }

    @Test
    fun `resistance stiffens the further it is pulled`() {
        fun pull(distance: Double): Double {
            val camera = camera()
            camera.jump(to = camera.minPosition)
            camera.beginDrag()
            camera.drag(distance)
            return camera.minPosition - camera.position
        }

        val small = pull(0.1)
        val large = pull(0.8)
        assertTrue(large > small, "pulling further does move further")
        assertTrue(
            large / small < 8.0,
            "but not proportionally — eight times the pull must not give eight times the give",
        )
    }

    @Test
    fun `an over-pulled world returns on release`() {
        val camera = camera()
        camera.jump(to = camera.maxPosition)
        camera.beginDrag()
        camera.drag(-0.5)
        camera.endDrag(velocityX = 0.0)
        camera.run(2.0)

        assertEquals(camera.maxPosition, camera.position, 0.001)
    }

    @Test
    fun `focusing arrives at the target and stops`() {
        val camera = camera()
        camera.jump(to = 1.0)
        camera.focus(on = 3.5)
        camera.run(4.0)

        assertEquals(3.5, camera.position, 0.01)
        assertFalse(camera.isMoving)
    }

    @Test
    fun `focusing past the edge stops at the edge`() {
        val camera = camera()
        camera.focus(on = 99.0)
        camera.run(4.0)
        assertEquals(camera.maxPosition, camera.position, 0.01)
    }

    @Test
    fun `a touch abandons the focus immediately`() {
        val camera = camera()
        camera.jump(to = 1.0)
        camera.focus(on = 4.0)
        camera.advance(1.0 / 60.0)
        val interrupted = camera.position

        camera.beginDrag()
        camera.drag(0.0)
        camera.advance(1.0 / 60.0)

        assertEquals(interrupted, camera.position, 0.0001, "the camera must not keep travelling")
    }

    @Test
    fun `movement is the same however the frame rate falls`() {
        fun settle(step: Double): Double {
            val camera = camera()
            camera.jump(to = 2.0)
            camera.focus(on = 4.0)
            camera.run(3.0, step = step)
            return camera.position
        }
        // 120Hz, 60Hz and a bad 30Hz frame must agree, or the scene behaves
        // differently on a ProMotion iPad than on a phone.
        assertTrue(abs(settle(1.0 / 120.0) - settle(1.0 / 60.0)) < 0.01)
        assertTrue(abs(settle(1.0 / 60.0) - settle(1.0 / 30.0)) < 0.01)
    }

    @Test
    fun `progress reports how far through the world the camera is`() {
        val camera = camera()
        camera.jump(to = camera.minPosition)
        assertEquals(0.0, camera.progress, 0.0001)
        camera.jump(to = camera.maxPosition)
        assertEquals(1.0, camera.progress, 0.0001)
    }

    @Test
    fun `a resize keeps the camera inside the new world`() {
        val camera = camera(world = 6.0)
        camera.jump(to = 5.5)
        camera.resize(worldWidths = 2.0)
        assertEquals(1.5, camera.position, 0.0001)
    }
}
