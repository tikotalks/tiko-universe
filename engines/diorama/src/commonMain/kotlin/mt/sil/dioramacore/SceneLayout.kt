package mt.sil.dioramacore

import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.roundToInt

/** A viewport, in whatever unit the renderer draws in. */
public data class Viewport(val width: Double, val height: Double) {
    public val aspect: Double get() = if (height <= 0.0) 1.0 else width / height
}

/** Where an element ends up on screen, and how it should look there. */
public data class PlacedElement(
    val id: String,
    val asset: String,
    /** Centre, in viewport units, relative to the viewport's top-left. */
    val x: Double,
    val y: Double,
    /** Height in viewport units. Width is the renderer's business, since only
     *  it knows the image's aspect. */
    val height: Double,
    val anchorX: Double,
    val anchorY: Double,
    val flipX: Boolean,
    val z: Double,
    // Carried through rather than looked up: a repeated element is placed under
    // a derived id, so anything that matched a placement back to its authored
    // element by id silently missed every repeat.
    val kind: SceneElementKind,
    val interactive: Boolean,
    val hitPadding: Double,
    val behaviour: SceneBehaviour,
    val ref: String?,
    val haze: Double,
    val saturation: Double,
    val contrast: Double,
    val blur: Double,
    val shadow: Double,
)

/**
 * Turns a scene plus a camera into positions.
 *
 * The scene is authored once in normalised units and this is the only place
 * that knows how those become a screen — so the same authored world composes on
 * a 4:3 iPad and a 19.5:9 phone without being re-authored, and without being
 * stretched.
 */
public object SceneLayout {
    /**
     * Everything on one layer, placed for the current camera.
     *
     * Elements outside the viewport are still returned: culling is the
     * renderer's decision, and it knows its own margins.
     */
    public fun place(
        layer: SceneLayer,
        camera: SceneCamera,
        viewport: Viewport,
        worldWidths: Double,
        endless: Boolean = false,
    ): List<PlacedElement> {
        val span = layerSpan(layer, worldWidths)
        val travelled = (camera.position - camera.minPosition)
        val layerOffset = Parallax.offset(travelled, layer.parallax) * viewport.width
        val verticalOffset = Parallax.verticalOffset(camera.progress, layer.parallaxY, 1.0) * viewport.height

        val haze = DepthTreatment.haze(layer.depth)
        val saturation = DepthTreatment.saturation(layer.depth)
        val contrast = DepthTreatment.contrast(layer.depth)
        val blur = DepthTreatment.blur(layer.depth)
        val shadow = DepthTreatment.shadow(layer.depth)

        return layer.elements.flatMap { expand(it, endless) }.flatMap { element ->
            val home = element.x * span * viewport.width - layerOffset
            tileOffsets(home, span * viewport.width, viewport.width, endless).map { tile ->
                placed(element, tile.first, tile.second, verticalOffset, viewport, haze, saturation, contrast, blur, shadow)
            }
        }
    }

    /**
     * Where the visible copies of one element sit, and which lap each belongs
     * to.
     *
     * A bounded world has exactly one copy. An endless one repeats every
     * [period], and only the laps that actually reach the screen are returned —
     * so the number of placements stays flat however far the world is scrolled.
     */
    private fun tileOffsets(
        home: Double,
        period: Double,
        viewportWidth: Double,
        endless: Boolean,
    ): List<Pair<Double, Int>> {
        if (!endless || period <= 0.0) return listOf(home to 0)
        // A whole viewport of margin either side: an element may be wider than
        // the screen, and only the renderer knows how wide, so this errs long.
        val margin = viewportWidth
        val first = ceil((-margin - home) / period)
        val last = floor((viewportWidth + margin - home) / period)
        if (last < first) return emptyList()
        if (last - first > MAX_TILES) return listOf(home to 0)
        return (first.toInt()..last.toInt()).map { lap -> (home + lap * period) to lap }
    }

    private fun placed(
        element: SceneElement,
        x: Double,
        lap: Int,
        verticalOffset: Double,
        viewport: Viewport,
        haze: Double,
        saturation: Double,
        contrast: Double,
        blur: Double,
        shadow: Double,
    ): PlacedElement =
            PlacedElement(
                // A lap's copy is its own thing on screen, so it gets its own
                // id: it bobs to its own phase and can be tapped in its own
                // right. The id is stable — lap 2 stays lap 2 — so a renderer
                // can keep its node while the copy is on screen.
                id = if (lap == 0) element.id else "${element.id}~$lap",
                asset = element.asset,
                x = x,
                y = element.y * viewport.height + verticalOffset,
                height = element.height * viewport.height,
                anchorX = element.anchorX,
                anchorY = element.anchorY,
                flipX = element.flipX,
                z = element.z,
                kind = element.kind,
                interactive = element.interactive,
                hitPadding = element.hitPadding,
                behaviour = element.behaviour,
                ref = element.ref,
                haze = haze,
                saturation = saturation,
                contrast = contrast,
                blur = blur,
                shadow = shadow,
            )

    /**
     * One authored element becomes however many copies it takes to cover its
     * layer. Ids stay stable and distinct — `ledge`, `ledge#1`, `ledge#2` — so
     * hit testing, idle phases and focus all keep working per copy.
     */
    public fun expand(element: SceneElement, endless: Boolean = false): List<SceneElement> {
        if (element.repeatSpacing <= 0.0) return listOf(element)

        val copies = mutableListOf<SceneElement>()
        var index = 0
        val spacing = if (endless) tilingSpacing(element.repeatSpacing) else element.repeatSpacing
        var x = element.x
        // A bounded layer is covered to its end plus one, so the last copy's own
        // width still reaches the edge. An endless one stops just short of 1.0
        // instead: the lap after it supplies that copy, and drawing it here too
        // would double it up right on the join.
        val limit = if (endless) 1.0 - spacing / 2.0 else 1.0 + element.repeatSpacing
        while (x <= limit && index < MAX_REPEATS) {
            copies += element.copy(
                id = if (index == 0) element.id else "${element.id}#$index",
                x = x,
                flipX = if (element.alternateFlip && index % 2 == 1) !element.flipX else element.flipX,
            )
            index += 1
            x = element.x + spacing * index
        }
        return copies
    }

    /**
     * The nearest spacing that divides the lap exactly.
     *
     * An endless layer repeats its content every lap, so a spacing that does
     * not fit a whole number of times leaves a gap or an overlap at the join —
     * the one place a seam would be visible. Snapping is a few thousandths of a
     * shift nobody can see, in exchange for a join nobody can find.
     */
    public fun tilingSpacing(spacing: Double): Double {
        if (spacing <= 0.0 || spacing >= 1.0) return spacing
        val fits = (1.0 / spacing).roundToInt().coerceAtLeast(1)
        return 1.0 / fits
    }

    /** A guard against an authoring slip turning into thousands of nodes. */
    public const val MAX_REPEATS: Int = 200

    /** The same guard for laps: a layer that barely moves has a short period,
     *  and a short period over a wide screen is a lot of copies. */
    public const val MAX_TILES: Int = 64

    /**
     * How wide a layer is, in viewport widths.
     *
     * A layer only has to cover the ground it actually travels over. A sky at
     * 0.02 barely moves, so it needs barely more than one screen; the
     * foreground at 1.10 sweeps past faster than the camera and needs more than
     * the world is wide. Authoring x as 0…1 *through the scene* and letting
     * each layer stretch that over its own travel is what keeps a scene
     * authorable: put the fort at 0.05 and the town at 0.7 and every layer
     * agrees where that is, whatever its parallax.
     */
    public fun layerSpan(layer: SceneLayer, worldWidths: Double): Double =
        (worldWidths - 1.0).coerceAtLeast(0.0) * layer.parallax + 1.0

    /**
     * Where the camera has to sit for an element to be centred on screen.
     *
     * Layer-aware on purpose: the same authored x is a different camera
     * position for a far layer than for a near one, and focusing a landmark
     * using the world's coordinates instead of its layer's would leave it off
     * to one side.
     */
    public fun cameraPositionCentring(
        element: SceneElement,
        layer: SceneLayer,
        camera: SceneCamera,
        worldWidths: Double,
    ): Double {
        if (layer.parallax <= 0.0) return camera.position
        val span = layerSpan(layer, worldWidths)
        val travelled = (element.x * span - 0.5) / layer.parallax
        val target = camera.minPosition + travelled
        return if (camera.endless) target else target.coerceIn(camera.minPosition, camera.maxPosition)
    }

}
