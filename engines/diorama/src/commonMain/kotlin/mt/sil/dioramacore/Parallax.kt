package mt.sil.dioramacore

/**
 * Where a layer sits for a given camera position.
 *
 * This is the whole of the parallax rule, in one place, so iOS and Android
 * cannot disagree about it: a layer's offset is the camera's offset scaled by
 * the layer's own factor. A factor below 1 lags behind the camera and reads as
 * distance; above 1 outruns it and reads as nearness.
 */
public object Parallax {
    /**
     * The horizontal offset to apply to a layer, in the same units as
     * [cameraOffset].
     *
     * [cameraOffset] is how far the camera has moved from the world's origin.
     */
    public fun offset(cameraOffset: Double, factor: Double): Double = cameraOffset * factor

    /**
     * The vertical offset, which is deliberately tiny. A scene where the
     * background rises and falls as much as the foreground reads as a web
     * parallax demo rather than as a physical box.
     */
    public fun verticalOffset(cameraOffset: Double, factor: Double, span: Double): Double {
        if (span <= 0.0) return 0.0
        // Normalise the camera's travel to -1…1 so vertical drift is bounded by
        // the layer's factor however wide the world happens to be.
        val progress = ((cameraOffset / span) * 2.0 - 1.0).coerceIn(-1.0, 1.0)
        return progress * factor
    }
}
