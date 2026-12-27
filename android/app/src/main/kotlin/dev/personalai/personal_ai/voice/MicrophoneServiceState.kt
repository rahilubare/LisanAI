package dev.personalai.personal_ai.voice

import kotlin.math.sqrt

/**
 * Pure Kotlin state definitions, transition guards, and local-only audio level
 * math for [LisanMicrophoneService].
 *
 * Kept free of Android framework dependencies so core lifecycle logic can be
 * verified directly with fast JVM JUnit tests.
 */
enum class MicrophoneServiceStatus(val wireValue: String) {
    STOPPED("stopped"),
    STARTING("starting"),
    LISTENING("listening"),
    PAUSED("paused"),
    INTERRUPTED("interrupted"),
    ERROR("error"),
}

enum class MicrophoneErrorCode(val wireValue: String) {
    NONE("none"),
    PERMISSION_DENIED("permission_denied"),
    PERMISSION_PERMANENTLY_DENIED("permission_permanently_denied"),
    NOTIFICATION_PERMISSION_DENIED("notification_permission_denied"),
    APP_NOT_VISIBLE("app_not_visible"),
    SERVICE_START_RESTRICTED("service_start_restricted"),
    AUDIO_INIT_FAILED("audio_init_failed"),
    AUDIO_READ_ERROR("audio_read_error"),
    AUDIO_INTERRUPTED("audio_interrupted"),
    ALREADY_CAPTURING("already_capturing"),
    UNKNOWN("unknown"),
}

data class MicrophoneStateSnapshot(
    val status: MicrophoneServiceStatus = MicrophoneServiceStatus.STOPPED,
    val audioLevel: Double = 0.0,
    val framesCaptured: Long = 0L,
    val sampleRateHz: Int = DEFAULT_SAMPLE_RATE_HZ,
    val isServiceRunning: Boolean = false,
    val microphonePermissionGranted: Boolean = false,
    val notificationPermissionGranted: Boolean = true,
    val errorCode: MicrophoneErrorCode = MicrophoneErrorCode.NONE,
    val errorMessage: String? = null,
    val updatedAtMs: Long = 0L,
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "status" to status.wireValue,
        "audioLevel" to audioLevel.coerceIn(0.0, 1.0),
        "framesCaptured" to framesCaptured,
        "sampleRateHz" to sampleRateHz,
        "isServiceRunning" to isServiceRunning,
        "microphonePermissionGranted" to microphonePermissionGranted,
        "notificationPermissionGranted" to notificationPermissionGranted,
        "errorCode" to errorCode.wireValue,
        "errorMessage" to errorMessage,
        "updatedAtMs" to updatedAtMs,
    )

    companion object {
        const val DEFAULT_SAMPLE_RATE_HZ = 16000
    }
}

object MicrophoneStateMachine {
    fun canStartCapture(current: MicrophoneServiceStatus): Boolean {
        return current == MicrophoneServiceStatus.STOPPED ||
            current == MicrophoneServiceStatus.PAUSED ||
            current == MicrophoneServiceStatus.INTERRUPTED ||
            current == MicrophoneServiceStatus.ERROR
    }

    fun canPause(current: MicrophoneServiceStatus): Boolean {
        return current == MicrophoneServiceStatus.LISTENING ||
            current == MicrophoneServiceStatus.STARTING
    }

    fun canResume(current: MicrophoneServiceStatus): Boolean {
        return current == MicrophoneServiceStatus.PAUSED ||
            current == MicrophoneServiceStatus.INTERRUPTED ||
            current == MicrophoneServiceStatus.ERROR
    }

    fun canStop(current: MicrophoneServiceStatus): Boolean {
        return current != MicrophoneServiceStatus.STOPPED
    }
}

/**
 * Computes a normalized RMS amplitude in [0.0, 1.0] from 16-bit PCM samples.
 * Audio samples are never stored, logged, or transmitted.
 */
object AudioLevelCalculator {
    private const val MAX_INT16 = 32768.0

    fun computeNormalizedRms(samples: ShortArray, count: Int): Double {
        if (samples.isEmpty() || count <= 0) return 0.0
        val safeCount = count.coerceAtMost(samples.size)
        var sumSquares = 0.0
        for (i in 0 until safeCount) {
            val normalized = samples[i] / MAX_INT16
            sumSquares += normalized * normalized
        }
        val rms = sqrt(sumSquares / safeCount)
        // Boost low conversational speech gently for visual feedback while capping at 1.0.
        return (rms * 3.2).coerceIn(0.0, 1.0)
    }
}
