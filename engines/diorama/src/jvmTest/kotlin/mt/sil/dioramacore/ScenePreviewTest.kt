package mt.sil.dioramacore

import java.io.File
import kotlin.test.Test
import kotlin.test.assertTrue

/**
 * Emits the engine's real placements for the authored Malta scene at several
 * camera positions, so a composited preview can be checked by eye before any
 * renderer exists. Writes only when asked, so ordinary test runs stay silent.
 */
class ScenePreviewTest {

    @Test
    fun `the authored Malta scene is fit to show`() {
        val file = File("../../packages/geography/content/country-worlds/MLT.json")
        if (!file.exists()) return
        val scene = SceneCodec.decode(file.readText())

        val problems = SceneCodec.problems(scene)
        assertTrue(problems.isEmpty(), "Malta scene: ${problems.joinToString("; ")}")

        val out = System.getenv("DIORAMA_PREVIEW_OUT") ?: return
        val viewport = Viewport(width = 1366.0, height = 1024.0)
        val camera = SceneCamera(scene.worldWidths)

        val frames = listOf(0.0, 0.25, 0.5, 0.75, 1.0)
        val json = StringBuilder("{\"viewport\":[${viewport.width},${viewport.height}],\"frames\":[")
        frames.forEachIndexed { frameIndex, progress ->
            camera.jump(camera.minPosition + (camera.maxPosition - camera.minPosition) * progress)
            if (frameIndex > 0) json.append(",")
            json.append("[")
            scene.layers.forEachIndexed { layerIndex, layer ->
                val placed = SceneLayout.place(layer, camera, viewport, scene.worldWidths)
                placed.forEachIndexed { index, e ->
                    if (layerIndex > 0 || index > 0) json.append(",")
                    json.append(
                        """{"asset":"${e.asset}","x":${e.x},"y":${e.y},"h":${e.height},""" +
                            """"ax":${e.anchorX},"ay":${e.anchorY},"flip":${e.flipX},""" +
                            """"haze":${e.haze},"sat":${e.saturation},"blur":${e.blur}}""",
                    )
                }
            }
            json.append("]")
        }
        json.append("]}")
        File(out).writeText(json.toString())
    }
}
