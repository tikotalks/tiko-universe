package mt.sil.dioramacore

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class ParallaxTest {

    @Test
    fun `a layer moves by its own factor`() {
        assertEquals(30.0, Parallax.offset(cameraOffset = 100.0, factor = 0.30), 0.0001)
        assertEquals(110.0, Parallax.offset(cameraOffset = 100.0, factor = 1.10), 0.0001)
    }

    @Test
    fun `distance lags and nearness outruns`() {
        val camera = 400.0
        val sky = Parallax.offset(camera, 0.02)
        val world = Parallax.offset(camera, 0.55)
        val foreground = Parallax.offset(camera, 1.10)

        assertTrue(sky < world, "the sky must barely move")
        assertTrue(world < camera, "the world lags the camera")
        assertTrue(foreground > camera, "and the foreground outruns it — that is the depth cue")
    }

    @Test
    fun `a still camera moves nothing`() {
        assertEquals(0.0, Parallax.offset(0.0, 1.1), 0.0001)
    }

    @Test
    fun `vertical drift is bounded whatever the world's width`() {
        // Whether the world is two screens or twenty, the vertical shift over
        // the whole traverse is the same — otherwise wide countries would pitch
        // alarmingly and small ones not at all.
        val narrow = Parallax.verticalOffset(cameraOffset = 1.0, factor = 0.02, span = 1.0)
        val wide = Parallax.verticalOffset(cameraOffset = 20.0, factor = 0.02, span = 20.0)
        assertEquals(narrow, wide, 0.0001)
    }

    @Test
    fun `vertical drift runs from one end of the world to the other`() {
        val left = Parallax.verticalOffset(0.0, factor = 0.02, span = 1.0)
        val middle = Parallax.verticalOffset(0.5, factor = 0.02, span = 1.0)
        val right = Parallax.verticalOffset(1.0, factor = 0.02, span = 1.0)

        assertEquals(-0.02, left, 0.0001)
        assertEquals(0.0, middle, 0.0001)
        assertEquals(0.02, right, 0.0001)
    }
}

class DepthTreatmentTest {

    @Test
    fun `the focal plane is untouched`() {
        assertEquals(0.0, DepthTreatment.haze(1.0), 0.0001)
        assertEquals(0.0, DepthTreatment.blur(1.0), 0.0001)
    }

    @Test
    fun `distance hazes and drains colour`() {
        assertTrue(DepthTreatment.haze(0.1) > DepthTreatment.haze(0.6))
        assertTrue(DepthTreatment.saturation(0.1) < DepthTreatment.saturation(0.9))
        assertTrue(DepthTreatment.contrast(0.1) < DepthTreatment.contrast(0.9))
    }

    @Test
    fun `nearness is emphasised but never garish`() {
        assertTrue(DepthTreatment.saturation(1.4) <= 1.12)
        assertTrue(DepthTreatment.shadow(1.4) <= 0.6)
    }

    @Test
    fun `blur never makes a landmark unrecognisable`() {
        // The brief is explicit: a child has to be able to name what they see.
        for (depth in listOf(0.0, 0.15, 0.3, 0.55, 0.68, 1.0)) {
            assertTrue(
                DepthTreatment.blur(depth) <= DepthTreatment.MAX_BLUR,
                "depth $depth blurred past the cap",
            )
        }
        assertTrue(DepthTreatment.blur(0.0) <= 1.5)
    }

    @Test
    fun `the near half of the scene is essentially sharp`() {
        // Haze gathers in the distance rather than spreading evenly, which is
        // what stops a mid-ground reading as fogged.
        assertTrue(DepthTreatment.haze(0.68) < 0.05, "the landmark plane must stay clear")
        assertTrue(DepthTreatment.blur(0.55) < 0.4, "and so must the world plane")
    }
}

class IdleMotionTest {

    @Test
    fun `phases are scattered but reproducible`() {
        assertEquals(IdleMotion.phase("cloud-1"), IdleMotion.phase("cloud-1"))
        val phases = listOf("cloud-1", "cloud-2", "cloud-3", "cloud-4").map(IdleMotion::phase)
        assertEquals(phases.size, phases.toSet().size, "clouds must not share a phase")
    }

    @Test
    fun `nothing in the scene shares a beat`() {
        val periods = listOf("a", "b", "c").map { IdleMotion.period(SceneBehaviour.BOB, it) }
        assertEquals(periods.size, periods.toSet().size)
        periods.forEach { assertTrue(it in 3.0..4.3, "a bob should stay near its nominal period") }
    }

    @Test
    fun `motion is small`() {
        // A calm world. Everything here is a nudge, not a bounce.
        for (seconds in 0..400) {
            val bob = IdleMotion.value(SceneBehaviour.BOB, "luzzu", seconds.toDouble())
            val breathe = IdleMotion.value(SceneBehaviour.BREATHE, "rabbit", seconds.toDouble())
            assertTrue(kotlin.math.abs(bob) <= 0.012)
            assertTrue(kotlin.math.abs(breathe) <= 0.008)
        }
    }

    @Test
    fun `reduce motion silences everything`() {
        for (behaviour in SceneBehaviour.entries) {
            assertEquals(
                0.0,
                IdleMotion.valueRespectingMotionPreference(behaviour, "x", 12.0, reduceMotion = true),
            )
        }
    }

    @Test
    fun `a still element stays still`() {
        assertEquals(0.0, IdleMotion.value(SceneBehaviour.NONE, "rotunda", 99.0))
    }
}
