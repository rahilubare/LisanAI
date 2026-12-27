package dev.personalai.personal_ai.voice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class LisanMicrophoneCoreTest {
    @Before
    fun setUp() {
        MicrophoneServiceController.resetForTesting()
    }

    @Test
    fun audioLevelCalculator_returnsZeroForSilenceOrEmpty() {
        assertEquals(0.0, AudioLevelCalculator.computeNormalizedRms(ShortArray(0), 0), 0.0001)
        assertEquals(0.0, AudioLevelCalculator.computeNormalizedRms(ShortArray(1600), 1600), 0.0001)
        assertEquals(0.0, AudioLevelCalculator.computeNormalizedRms(shortArrayOf(12000), 0), 0.0001)
    }

    @Test
    fun audioLevelCalculator_computesClampedLevelForLoudSignal() {
        val loud = ShortArray(1600) { Short.MAX_VALUE }
        val level = AudioLevelCalculator.computeNormalizedRms(loud, loud.size)
        assertEquals(1.0, level, 0.0001)
    }

    @Test
    fun audioLevelCalculator_respectsPartialReadCount() {
        val samples = ShortArray(100)
        // First 50 samples silent, last 50 loud -> partial read of 50 must stay 0.0.
        for (i in 50 until 100) {
            samples[i] = Short.MAX_VALUE
        }
        assertEquals(0.0, AudioLevelCalculator.computeNormalizedRms(samples, 50), 0.0001)
        assertTrue(AudioLevelCalculator.computeNormalizedRms(samples, 100) > 0.5)
    }

    @Test
    fun stateMachine_validatesLifecycleTransitions() {
        assertTrue(MicrophoneStateMachine.canStartCapture(MicrophoneServiceStatus.STOPPED))
        assertTrue(MicrophoneStateMachine.canStartCapture(MicrophoneServiceStatus.PAUSED))
        assertTrue(MicrophoneStateMachine.canStartCapture(MicrophoneServiceStatus.INTERRUPTED))
        assertTrue(MicrophoneStateMachine.canStartCapture(MicrophoneServiceStatus.ERROR))
        assertFalse(MicrophoneStateMachine.canStartCapture(MicrophoneServiceStatus.LISTENING))
        assertFalse(MicrophoneStateMachine.canStartCapture(MicrophoneServiceStatus.STARTING))

        assertTrue(MicrophoneStateMachine.canPause(MicrophoneServiceStatus.LISTENING))
        assertFalse(MicrophoneStateMachine.canPause(MicrophoneServiceStatus.PAUSED))
        assertFalse(MicrophoneStateMachine.canPause(MicrophoneServiceStatus.STOPPED))

        assertTrue(MicrophoneStateMachine.canResume(MicrophoneServiceStatus.PAUSED))
        assertTrue(MicrophoneStateMachine.canResume(MicrophoneServiceStatus.INTERRUPTED))
        assertFalse(MicrophoneStateMachine.canResume(MicrophoneServiceStatus.LISTENING))

        assertFalse(MicrophoneStateMachine.canStop(MicrophoneServiceStatus.STOPPED))
        assertTrue(MicrophoneStateMachine.canStop(MicrophoneServiceStatus.LISTENING))
        assertTrue(MicrophoneStateMachine.canStop(MicrophoneServiceStatus.PAUSED))
    }

    @Test
    fun controller_enforcesSingleCaptureOwner() {
        assertTrue(MicrophoneServiceController.tryAcquireCapture("service-A"))
        assertTrue(MicrophoneServiceController.isCaptureLocked())
        // Same owner re-acquiring is idempotent.
        assertTrue(MicrophoneServiceController.tryAcquireCapture("service-A"))
        // Second owner must be blocked while service-A holds capture.
        assertFalse(MicrophoneServiceController.tryAcquireCapture("service-B"))
        // Non-owner cannot release service-A's lock.
        MicrophoneServiceController.releaseCapture("service-B")
        assertTrue(MicrophoneServiceController.isCaptureLocked())
        // Owner releasing clears lock for future capture.
        MicrophoneServiceController.releaseCapture("service-A")
        assertFalse(MicrophoneServiceController.isCaptureLocked())
        assertTrue(MicrophoneServiceController.tryAcquireCapture("service-B"))
    }

    @Test
    fun controller_updatesSnapshotAndNotifiesListeners() {
        val observed = mutableListOf<MicrophoneStateSnapshot>()
        val listener: (MicrophoneStateSnapshot) -> Unit = { observed.add(it) }
        MicrophoneServiceController.addListener(listener)

        MicrophoneServiceController.update {
            it.copy(
                status = MicrophoneServiceStatus.LISTENING,
                audioLevel = 0.42,
                framesCaptured = 3200L,
                isServiceRunning = true,
                microphonePermissionGranted = true,
                notificationPermissionGranted = true,
            )
        }

        assertTrue(observed.size >= 2)
        val latest = observed.last()
        assertEquals(MicrophoneServiceStatus.LISTENING, latest.status)
        assertEquals(0.42, latest.audioLevel, 0.0001)
        assertEquals(3200L, latest.framesCaptured)
        assertTrue(latest.isServiceRunning)
        assertEquals("listening", latest.toMap()["status"])

        MicrophoneServiceController.removeListener(listener)
    }
}
