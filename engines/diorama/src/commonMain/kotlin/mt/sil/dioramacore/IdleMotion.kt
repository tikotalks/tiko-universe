package mt.sil.dioramacore

import kotlin.math.PI
import kotlin.math.sin

/**
 * The small movements that stop a scene looking like a photograph.
 *
 * Each element gets its own phase and period derived from its id, so a row of
 * clouds never breathes in unison — but derived *deterministically*, so the two
 * platforms and a screenshot test all agree, and a scene looks the same every
 * time a child opens it.
 */
public object IdleMotion {
    /** A stable 0…1 from an id, so phases are scattered but reproducible. */
    public fun phase(id: String): Double {
        var hash = 2166136261u
        for (char in id) {
            hash = hash xor char.code.toUInt()
            hash *= 16777619u
        }
        return (hash % 10_000u).toDouble() / 10_000.0
    }

    /** Period in seconds for a behaviour, scattered around its nominal value. */
    public fun period(behaviour: SceneBehaviour, id: String): Double {
        val nominal = when (behaviour) {
            SceneBehaviour.NONE -> 0.0
            SceneBehaviour.DRIFT -> 220.0
            SceneBehaviour.BOB -> 3.6
            SceneBehaviour.SWAY -> 5.2
            SceneBehaviour.BREATHE -> 4.4
        }
        // ±15%, so nothing in the scene shares a beat.
        return nominal * (0.85 + phase(id) * 0.3)
    }

    /**
     * The offset for a behaviour at a moment, as a fraction of the element's
     * own height (or radians, for [SceneBehaviour.SWAY]).
     *
     * Amplitudes are small by design. The brief is a calm world, and a scene
     * where everything visibly wobbles reads as a cartoon rather than as a
     * miniature.
     */
    public fun value(behaviour: SceneBehaviour, id: String, seconds: Double): Double {
        val period = period(behaviour, id)
        if (period <= 0.0) return 0.0
        val angle = (seconds / period + phase(id)) * 2.0 * PI
        return when (behaviour) {
            SceneBehaviour.NONE -> 0.0
            SceneBehaviour.DRIFT -> ((seconds / period + phase(id)) % 1.0)
            SceneBehaviour.BOB -> sin(angle) * 0.012
            SceneBehaviour.SWAY -> sin(angle) * 0.018
            SceneBehaviour.BREATHE -> sin(angle) * 0.008
        }
    }

    /** Everything above, silenced. Reduce Motion is honoured by the engine so
     *  no renderer can forget to. */
    public fun valueRespectingMotionPreference(
        behaviour: SceneBehaviour,
        id: String,
        seconds: Double,
        reduceMotion: Boolean,
    ): Double = if (reduceMotion) 0.0 else value(behaviour, id, seconds)
}
