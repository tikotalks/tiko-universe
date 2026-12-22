package mt.sil.dioramacore

import kotlin.math.abs
import kotlin.math.max

/**
 * What the child just touched.
 *
 * Deliberately not alpha-accurate. Rendered art has ragged transparent edges
 * and a four-year-old's finger lands where it lands, so hit regions are
 * authored rectangles with a floor on their size. A cactus in the foreground
 * also must not swallow taps meant for the town behind it, so only elements
 * marked interactive are candidates at all.
 */
public object SceneHitTesting {
    /**
     * The smallest a touch target may be, in viewport-height fractions.
     * Roughly a 44-point target on a phone, which is the accessibility floor.
     */
    public const val MINIMUM_TARGET: Double = 0.06

    /**
     * The interactive element under a point, or null.
     *
     * Nearest first: layers are given deepest-first, as they are drawn, so the
     * search runs backwards and the thing on top wins — which is what the child
     * sees and therefore what they mean.
     */
    public fun hit(
        point: Point,
        layers: List<List<PlacedElement>>,
        viewport: Viewport,
    ): String? {
        // Nearest first: layers arrive deepest-first, as they are drawn, so the
        // search runs backwards and the thing on top wins — which is what the
        // child sees and therefore what they mean.
        for (placed in layers.reversed()) {
            for (element in placed.reversed()) {
                if (!element.interactive) continue
                if (bounds(element, viewport).contains(point)) return element.id
            }
        }
        return null
    }

    /** The touch rectangle for one placed element, in viewport units. */
    public fun bounds(
        element: PlacedElement,
        viewport: Viewport,
        aspect: Double = 1.0,
    ): Rect {
        val floor = MINIMUM_TARGET * viewport.height
        val height = max(element.height, floor)
        val width = max(element.height * aspect, floor)
        val padding = element.hitPadding * viewport.height

        return Rect(
            x = element.x - width * element.anchorX - padding,
            y = element.y - height * element.anchorY - padding,
            width = width + padding * 2.0,
            height = height + padding * 2.0,
        )
    }

    /** Which of two candidates is the better answer for a sloppy touch: the one
     *  whose centre is nearer. Used when hit regions overlap. */
    public fun nearest(point: Point, candidates: List<Rect>): Int? {
        if (candidates.isEmpty()) return null
        var bestIndex = 0
        var bestDistance = Double.MAX_VALUE
        candidates.forEachIndexed { index, rect ->
            val dx = abs(rect.centerX - point.x)
            val dy = abs(rect.centerY - point.y)
            val distance = dx * dx + dy * dy
            if (distance < bestDistance) {
                bestDistance = distance
                bestIndex = index
            }
        }
        return bestIndex
    }
}

public data class Point(val x: Double, val y: Double)

public data class Rect(val x: Double, val y: Double, val width: Double, val height: Double) {
    public val centerX: Double get() = x + width / 2.0
    public val centerY: Double get() = y + height / 2.0

    public fun contains(point: Point): Boolean =
        point.x >= x && point.x <= x + width && point.y >= y && point.y <= y + height
}
