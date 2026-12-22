package mt.sil.dioramacore

import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.sign

/** Tunables for [SceneCamera]. Authored per product, not per scene. */
public data class CameraSettings(
    /** How quickly a flick dies away. Higher stops sooner. */
    val decelerationPerSecond: Double = 3.4,
    /** Below this speed the camera is considered stopped, in world units/s. */
    val restingSpeed: Double = 0.0005,
    /** How far past the end the world can be pulled, as a fraction of the
     *  viewport. Small on purpose: this is resistance, not a trampoline. */
    val overscroll: Double = 0.12,
    /** How quickly an over-pulled world returns. */
    val settleRate: Double = 9.0,
    /** How quickly a focus animation converges. */
    val focusRate: Double = 5.5,
)

/**
 * The camera that slides a world past the viewport.
 *
 * Position is in **viewport widths** from the world's left edge, so it shares
 * the scene's units and needs no pixels. All of it — momentum, bounds, the
 * elastic pull at either end, focusing on a thing — lives here rather than in a
 * gesture recogniser, because two platforms writing this twice is two
 * platforms that feel different.
 *
 * The camera is advanced by the renderer's clock via [advance]; it never owns a
 * timer of its own.
 */
public class SceneCamera(
    worldWidths: Double,
    private val settings: CameraSettings = CameraSettings(),
    /** An endless world has no ends, so nothing to resist, settle or clamp. */
    public val endless: Boolean = false,
) {
    private var world: Double = worldWidths.coerceAtLeast(1.0)

    /** Camera centre, in viewport widths from the world's left edge. */
    public var position: Double = 0.5
        private set

    private var velocity: Double = 0.0
    private var dragging: Boolean = false
    private var focusTarget: Double? = null

    /** The leftmost and rightmost the camera may rest. */
    public val minPosition: Double get() = if (world <= 1.0) world / 2.0 else 0.5
    public val maxPosition: Double get() = if (world <= 1.0) world / 2.0 else world - 0.5

    /** True while the camera still has something to do. */
    public val isMoving: Boolean
        get() = dragging || focusTarget != null || abs(velocity) > settings.restingSpeed ||
            (!endless && (position < minPosition || position > maxPosition))

    /** How far through the world the camera is, 0…1. */
    public val progress: Double
        get() {
            if (endless) {
                // No end to be a fraction of, so progress is where you are in
                // the current lap. It still runs 0…1 and still wraps smoothly,
                // which is all a vertical parallax asks of it.
                val lap = (position - minPosition) / world
                return lap - floor(lap)
            }
            val span = maxPosition - minPosition
            return if (span <= 0.0) 0.0 else ((position - minPosition) / span).coerceIn(0.0, 1.0)
        }

    /** The world got wider, or the viewport changed shape. */
    public fun resize(worldWidths: Double) {
        world = worldWidths.coerceAtLeast(1.0)
        if (!endless) position = position.coerceIn(minPosition, maxPosition)
    }

    /** Put the camera somewhere without animating — used on first show. */
    public fun jump(to: Double) {
        position = if (endless) to else to.coerceIn(minPosition, maxPosition)
        velocity = 0.0
        focusTarget = null
    }

    public fun beginDrag() {
        dragging = true
        velocity = 0.0
        focusTarget = null
    }

    /**
     * Move by a finger delta in viewport widths. Dragging the world left moves
     * the camera right, so the caller passes the finger's movement and this
     * inverts it.
     *
     * Past either end the movement is progressively resisted rather than
     * stopped dead, which is what makes an end feel like an end instead of a
     * wall.
     */
    public fun drag(deltaX: Double) {
        val proposed = position - deltaX
        if (endless) {
            position = proposed
            return
        }
        position = when {
            proposed < minPosition -> minPosition - resist(minPosition - proposed)
            proposed > maxPosition -> maxPosition + resist(proposed - maxPosition)
            else -> proposed
        }
    }

    /** Let go, carrying the finger's speed in viewport widths per second. */
    public fun endDrag(velocityX: Double) {
        dragging = false
        velocity = -velocityX
    }

    /** Move to centre on a world position, gently. */
    public fun focus(on: Double) {
        focusTarget = if (endless) on else on.coerceIn(minPosition, maxPosition)
        velocity = 0.0
    }

    /** Abandon any focus and hand control straight back to the finger. */
    public fun cancelFocus() {
        focusTarget = null
    }

    /**
     * Advance by [seconds]. Returns true while the camera is still moving, so a
     * renderer can idle its clock when the scene is at rest.
     */
    public fun advance(seconds: Double): Boolean {
        if (seconds <= 0.0) return isMoving
        if (dragging) return true

        focusTarget?.let { target ->
            position += (target - position) * converge(settings.focusRate, seconds)
            if (abs(target - position) < settings.restingSpeed) {
                position = target
                focusTarget = null
            }
            return isMoving
        }

        if (abs(velocity) > settings.restingSpeed) {
            position += velocity * seconds
            velocity *= exp(-settings.decelerationPerSecond * seconds)
            if (abs(velocity) <= settings.restingSpeed) velocity = 0.0
        }

        // Outside the bounds the world is drawn back, and any remaining
        // momentum is dropped: a flick past the end should not keep fighting
        // the return.
        val bound = when {
            endless -> null
            position < minPosition -> minPosition
            position > maxPosition -> maxPosition
            else -> null
        }
        if (bound != null) {
            velocity = 0.0
            position += (bound - position) * converge(settings.settleRate, seconds)
            if (abs(bound - position) < settings.restingSpeed) position = bound
        }

        return isMoving
    }

    /**
     * Diminishing returns on an over-pull. The first few points move nearly
     * freely and it stiffens from there, which is the standard feel and the
     * reason an end reads as elastic rather than broken.
     */
    private fun resist(distance: Double): Double {
        val limit = settings.overscroll
        if (limit <= 0.0) return 0.0
        return (1.0 - 1.0 / (distance / limit + 1.0)) * limit
    }

    /** Frame-rate independent approach: the same fraction of the remaining
     *  distance per second, whatever the frame rate. */
    private fun converge(rate: Double, seconds: Double): Double = 1.0 - exp(-rate * seconds)

    /** The camera position that best shows a world x, honouring the bounds so
     *  focusing near an edge does not try to travel past it. */
    public fun positionShowing(worldX: Double): Double =
        if (endless) worldX else worldX.coerceIn(minPosition, maxPosition)

    /** Sign of travel, for a renderer that wants to lead the camera. */
    public val direction: Double get() = if (abs(velocity) <= settings.restingSpeed) 0.0 else sign(velocity)
}
