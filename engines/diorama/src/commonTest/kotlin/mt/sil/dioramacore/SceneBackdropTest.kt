package mt.sil.dioramacore

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class SceneBackdropTest {
    @Test
    fun `a hex colour becomes components`() {
        val backdrop = SceneBackdrop(sky = "#5BB4E8", ground = "#C98A3F")
        val sky = backdrop.skyColour!!
        assertEquals(0x5B / 255.0, sky.red, 1e-9)
        assertEquals(0xB4 / 255.0, sky.green, 1e-9)
        assertEquals(0xE8 / 255.0, sky.blue, 1e-9)
        assertEquals(0xC9 / 255.0, backdrop.groundColour!!.red, 1e-9)
    }

    @Test
    fun `a leading hash is optional`() {
        assertEquals(
            SceneBackdrop(sky = "#5BB4E8", ground = "#000000").skyColour,
            SceneBackdrop(sky = "5BB4E8", ground = "#000000").skyColour,
        )
    }

    // Anything that is not a colour is nothing, rather than a wrong colour: a
    // scene with a typo falls back to whatever the renderer already had.
    @Test
    fun `nonsense is not a colour`() {
        assertNull(SceneBackdrop(sky = "blue", ground = "#000000").skyColour)
        assertNull(SceneBackdrop(sky = "#12345", ground = "#000000").skyColour)
        assertNull(SceneBackdrop(sky = "#GGGGGG", ground = "#000000").skyColour)
    }

    @Test
    fun `the horizon stays on screen`() {
        assertEquals(0.0, SceneBackdrop("#000000", "#000000", horizon = -2.0).horizonFraction)
        assertEquals(1.0, SceneBackdrop("#000000", "#000000", horizon = 9.0).horizonFraction)
        assertEquals(0.4, SceneBackdrop("#000000", "#000000", horizon = 0.4).horizonFraction)
    }

    // A scene authored before backdrops existed still decodes.
    @Test
    fun `a scene without a backdrop is still a scene`() {
        val scene = SceneCodec.decode(
            """
            {"id":"TST","worldWidths":3.0,"layers":[
              {"id":"a","depth":0.5,"parallax":0.5,"elements":[
                {"id":"e","asset":"a","x":0.0,"y":1.0,"height":0.5}]}]}
            """.trimIndent()
        )
        assertNull(scene.backdrop)
        assertTrue(scene.layers.isNotEmpty())
    }

    @Test
    fun `a backdrop decodes from a scene file`() {
        val scene = SceneCodec.decode(
            """
            {"id":"TST","worldWidths":3.0,
             "backdrop":{"sky":"#5BB4E8","ground":"#C98A3F","horizon":0.6},
             "layers":[{"id":"a","depth":0.5,"parallax":0.5,"elements":[
                {"id":"e","asset":"a","x":0.0,"y":1.0,"height":0.5}]}]}
            """.trimIndent()
        )
        assertEquals("#5BB4E8", scene.backdrop?.sky)
        assertEquals(0.6, scene.backdrop?.horizonFraction)
    }
}
