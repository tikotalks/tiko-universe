package mt.sil.dioramacore

import kotlin.math.pow

/**
 * The visual consequences of depth.
 *
 * Atmospheric perspective is what separates a diorama from a stack of cutouts,
 * and it is exactly the kind of rule that drifts between platforms if each
 * writes its own curve. Depth in, treatment out.
 *
 * Values are deliberately gentle. The brief for a children's scene is bright
 * and legible, so haze never approaches opacity and blur never reaches the
 * point where a landmark stops being recognisable.
 */
public object DepthTreatment {
    /** Blur radius in points at the scene's reference height. */
    public const val MAX_BLUR: Double = 1.5

    /** How much a far layer is washed toward the horizon colour, 0…1. */
    public fun haze(depth: Double): Double {
        val distance = (1.0 - depth).coerceIn(0.0, 1.0)
        // Squared so the near half of the scene stays essentially untouched and
        // the effect gathers in the far distance, as it does in air.
        return (distance.pow(2.0) * 0.35).coerceIn(0.0, 0.35)
    }

    /** Colour saturation multiplier. Distance drains colour; nearness adds a
     *  little, which is what makes a foreground read as close. */
    public fun saturation(depth: Double): Double =
        (0.82 + depth.coerceIn(0.0, 1.4) * 0.22).coerceIn(0.82, 1.12)

    /** Contrast multiplier, on the same principle as [saturation]. */
    public fun contrast(depth: Double): Double =
        (0.9 + depth.coerceIn(0.0, 1.4) * 0.12).coerceIn(0.9, 1.08)

    /**
     * Blur in points. Zero for anything at or nearer than the focal plane, and
     * capped low: a blurred landmark is a landmark a child cannot name.
     */
    public fun blur(depth: Double): Double {
        val distance = (1.0 - depth).coerceIn(0.0, 1.0)
        return (distance.pow(2.0) * MAX_BLUR).coerceIn(0.0, MAX_BLUR)
    }

    /** Shadow strength, 0…1. Near things sit on the ground harder. */
    public fun shadow(depth: Double): Double = (depth.coerceIn(0.0, 1.4) * 0.5).coerceIn(0.0, 0.6)
}
