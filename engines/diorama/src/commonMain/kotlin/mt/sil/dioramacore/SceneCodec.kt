package mt.sil.dioramacore

import kotlinx.serialization.json.Json

/**
 * Reading an authored scene.
 *
 * Decoding lives in the engine rather than in each renderer so a scene file
 * cannot mean one thing on iOS and another on Android — the same reason the
 * camera and the parallax rule live here.
 */
public object SceneCodec {
    private val json = Json {
        ignoreUnknownKeys = true
        explicitNulls = false
    }

    /** Decode an authored scene. Throws if the document is not a valid scene. */
    public fun decode(text: String): Scene = json.decodeFromString(Scene.serializer(), text)

    /** Decode, or null when the document cannot be read — for a renderer that
     *  would rather show nothing than crash a child's app. */
    public fun decodeOrNull(text: String): Scene? = runCatching { decode(text) }.getOrNull()

    /** Serialise a scene, for authoring tools and tests. */
    public fun encode(scene: Scene): String = json.encodeToString(Scene.serializer(), scene)

    /**
     * What is wrong with a scene, as human-readable lines. Empty means it is
     * fit to show.
     *
     * A scene that references a missing asset or places something outside the
     * world is authored, not coded, so it fails at author time here rather than
     * as a blank patch on a child's screen.
     */
    public fun problems(scene: Scene): List<String> {
        val problems = mutableListOf<String>()
        if (scene.worldWidths < 1.0) {
            problems += "worldWidths ${scene.worldWidths} is narrower than the screen"
        }
        if (scene.layers.isEmpty()) problems += "the scene has no layers"

        val seenLayers = mutableSetOf<String>()
        val seenElements = mutableSetOf<String>()
        for (layer in scene.layers) {
            if (!seenLayers.add(layer.id)) problems += "duplicate layer id '${layer.id}'"
            if (layer.parallax < 0.0) problems += "layer '${layer.id}' has a negative parallax"
            for (element in layer.elements) {
                if (!seenElements.add(element.id)) {
                    problems += "duplicate element id '${element.id}'"
                }
                if (element.x < 0.0 || element.x > 1.0) {
                    problems += "element '${element.id}' sits outside the world at x=${element.x}"
                }
                if (element.height <= 0.0) {
                    problems += "element '${element.id}' has no height"
                }
                if (element.asset.isBlank()) {
                    problems += "element '${element.id}' names no asset"
                }
            }
        }
        return problems
    }
}
