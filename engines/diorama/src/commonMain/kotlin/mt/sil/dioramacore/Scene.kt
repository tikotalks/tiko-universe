package mt.sil.dioramacore

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/**
 * A 2.5D layered scene: what is in it, how deep each thing sits, and how wide
 * the world is.
 *
 * Everything positional is **normalised**. `x` runs 0…1 across the world's
 * width and `y` runs 0…1 down the viewport height, so one authored scene works
 * on any screen without being re-authored per device. Nothing here knows what
 * a pixel is.
 */
@Serializable
public data class Scene(
    val id: String,
    /**
     * How many viewport widths the world spans. 1.0 is a scene that exactly
     * fills the screen and cannot be explored; 5.0 is five screens of world.
     */
    @SerialName("worldWidths") val worldWidths: Double,
    /**
     * Whether the world has ends at all.
     *
     * An endless world never stops: every layer tiles seamlessly at its own
     * parallax, so there is no wrap point to hide and no edge to bump into.
     * [worldWidths] still matters — it is how far you travel before the world
     * repeats, so a landmark comes round again every five screens rather than
     * every one.
     */
    val endless: Boolean = false,
    /**
     * What is behind the layers.
     *
     * Bands are slices, not full screens: they carry transparency above the
     * ground and they end somewhere. On a tall screen the art runs out, and
     * whatever is behind shows through — so a savannah appears to have a lake
     * in front of it unless something says the ground below the horizon is
     * earth. Declared rather than sampled from the art, because the art cannot
     * be asked what it means.
     */
    val backdrop: SceneBackdrop? = null,
    val layers: List<SceneLayer>,
) {
    /** Every element in the scene, deepest layer first. */
    public val elements: List<SceneElement> get() = layers.flatMap { it.elements }

    /** The element with this id, or null. */
    public fun element(id: String): SceneElement? = elements.firstOrNull { it.id == id }

    /** The layer an element belongs to, or null. */
    public fun layer(ofElement: String): SceneLayer? =
        layers.firstOrNull { layer -> layer.elements.any { it.id == ofElement } }
}

/**
 * The colours behind every layer: sky above the horizon, ground below it.
 *
 * Colours are `#RRGGBB`. The horizon is a fraction of the viewport measured
 * **down from the top**, matching every other `y` in a scene.
 */
@Serializable
public data class SceneBackdrop(
    val sky: String,
    val ground: String,
    /** Where the ground starts. Just above the middle suits most scenes. */
    val horizon: Double = 0.55,
) {
    /** The horizon, clamped to somewhere on screen. */
    public val horizonFraction: Double get() = horizon.coerceIn(0.0, 1.0)

    /** `sky` as a colour, or null if it is not a hex triplet. */
    public val skyColour: SceneColour? get() = SceneColour.parse(sky)

    /** And `ground`. */
    public val groundColour: SceneColour? get() = SceneColour.parse(ground)
}

/**
 * A colour, as red, green and blue in 0…1.
 *
 * Its own type rather than a `Triple`, which crosses into Swift as three boxed
 * optionals that every caller then has to unwrap.
 */
@Serializable
public data class SceneColour(
    val red: Double,
    val green: Double,
    val blue: Double,
) {
    public companion object {
        /** `#RRGGBB` or `RRGGBB`, else null — a typo is no colour, not a wrong one. */
        public fun parse(value: String): SceneColour? {
            val hex = value.removePrefix("#")
            if (hex.length != 6) return null
            val number = hex.toLongOrNull(16) ?: return null
            return SceneColour(
                red = ((number shr 16) and 0xFF) / 255.0,
                green = ((number shr 8) and 0xFF) / 255.0,
                blue = (number and 0xFF) / 255.0,
            )
        }
    }
}

/**
 * One depth plane. Everything on a layer shares its parallax, so depth is a
 * property of the layer rather than of each element — which is what stops a
 * scene drifting out of coherence as elements are added.
 */
@Serializable
public data class SceneLayer(
    val id: String,
    /**
     * 0 is infinitely far, 1 is the plane the camera is focused on, and above 1
     * is nearer than that. Drives the automatic depth treatment.
     */
    val depth: Double,
    /**
     * How far this layer moves for a unit of camera movement. Deliberately
     * separate from [depth]: depth is what a layer *looks* like, parallax is
     * how it *moves*, and an author will want to tune them independently.
     */
    val parallax: Double,
    /** Vertical parallax, normally a small fraction of the horizontal. */
    val parallaxY: Double = 0.0,
    val elements: List<SceneElement> = emptyList(),
)

/** What kind of thing an element is. The engine treats them all the same; a
 *  consumer uses this to decide behaviour, voice and importance. */
@Serializable
public enum class SceneElementKind {
    @SerialName("scenery") SCENERY,
    @SerialName("landmark") LANDMARK,
    @SerialName("animal") ANIMAL,
    @SerialName("person") PERSON,
    @SerialName("object") OBJECT,
}

/** A single placed thing. */
@Serializable
public data class SceneElement(
    val id: String,
    /** The image this element draws. Resolution is the consumer's problem. */
    val asset: String,
    val kind: SceneElementKind = SceneElementKind.SCENERY,
    /** 0…1 across the world. */
    val x: Double,
    /** 0…1 down the viewport. */
    val y: Double,
    /** Height as a fraction of the viewport height. Width follows the image. */
    val height: Double,
    /** Where the element's own origin sits, 0…1. Default is bottom-centre,
     *  because scenery is nearly always placed by where it meets the ground. */
    val anchorX: Double = 0.5,
    val anchorY: Double = 1.0,
    /** Draw order within the layer. */
    val z: Double = 0.0,
    val interactive: Boolean = false,
    /**
     * Extra touch margin as a fraction of viewport height. Rendered art has
     * transparent corners and children have imprecise fingers, so a hit region
     * is authored rather than taken from the alpha channel.
     */
    val hitPadding: Double = 0.0,
    /**
     * Draw the image mirrored. A coastline, a terrace or a ledge can be reused
     * along a world without the repeat being obvious, which is what makes a
     * shared biome library practical instead of needing unique art per country.
     */
    val flipX: Boolean = false,
    /**
     * Repeat this element along its layer every this much of the layer's span,
     * until the layer is covered. Zero places it once.
     *
     * A ground piece or a hedge is one authored element rather than a dozen
     * hand-placed copies, which is what stops a long world becoming a wall of
     * near-identical JSON — and what lets one biome asset stretch across a
     * country of any width.
     */
    val repeatSpacing: Double = 0.0,
    /** Mirror every other repeat, so a repeated piece does not read as a tile. */
    val alternateFlip: Boolean = false,
    /** Idle motion. See [SceneBehaviour]. */
    val behaviour: SceneBehaviour = SceneBehaviour.NONE,
    /** Opaque to the engine: the consumer's own identifier for this thing. */
    val ref: String? = null,
)

/** Small, calm idle motions. The engine schedules them; the renderer performs
 *  them. Anything richer belongs to the consumer. */
@Serializable
public enum class SceneBehaviour {
    @SerialName("none") NONE,
    @SerialName("drift") DRIFT,
    @SerialName("bob") BOB,
    @SerialName("sway") SWAY,
    @SerialName("breathe") BREATHE,
}
