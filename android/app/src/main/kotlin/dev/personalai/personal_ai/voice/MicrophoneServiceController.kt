package dev.personalai.personal_ai.voice

import java.util.concurrent.CopyOnWriteArraySet
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference

/**
 * Thread-safe process-local coordinator shared between [LisanMicrophoneService]
 * and [MicrophoneChannel].
 *
 * Ensures:
 * - Single active AudioRecord capture owner across overlapping intents/services.
 * - Consistent state visibility when the Flutter Activity is minimized,
 *   destroyed, recreated, or controlled directly from the notification.
 */
object MicrophoneServiceController {
    private val snapshotRef = AtomicReference(MicrophoneStateSnapshot())
    private val captureLock = AtomicBoolean(false)
    private val activeServiceId = AtomicReference<String?>(null)
    private val listeners = CopyOnWriteArraySet<(MicrophoneStateSnapshot) -> Unit>()

    fun currentSnapshot(): MicrophoneStateSnapshot = snapshotRef.get()

    fun addListener(listener: (MicrophoneStateSnapshot) -> Unit) {
        listeners.add(listener)
        listener(snapshotRef.get())
    }

    fun removeListener(listener: (MicrophoneStateSnapshot) -> Unit) {
        listeners.remove(listener)
    }

    /**
     * Attempts to claim exclusive microphone capture ownership for [ownerId].
     * Returns false if another service instance currently owns capture.
     */
    fun tryAcquireCapture(ownerId: String): Boolean {
        val currentOwner = activeServiceId.get()
        if (currentOwner == ownerId && captureLock.get()) {
            return true
        }
        if (captureLock.compareAndSet(false, true)) {
            activeServiceId.set(ownerId)
            return true
        }
        return false
    }

    /**
     * Releases microphone capture ownership if held by [ownerId].
     */
    fun releaseCapture(ownerId: String) {
        if (activeServiceId.compareAndSet(ownerId, null)) {
            captureLock.set(false)
        }
    }

    /**
     * Force-clears lock only in tests or fatal teardown.
     */
    internal fun resetForTesting() {
        captureLock.set(false)
        activeServiceId.set(null)
        listeners.clear()
        snapshotRef.set(MicrophoneStateSnapshot())
    }

    fun isCaptureLocked(): Boolean = captureLock.get()

    fun update(transform: (MicrophoneStateSnapshot) -> MicrophoneStateSnapshot): MicrophoneStateSnapshot {
        while (true) {
            val prev = snapshotRef.get()
            val next = transform(prev).copy(updatedAtMs = System.currentTimeMillis())
            if (snapshotRef.compareAndSet(prev, next)) {
                notifyListeners(next)
                return next
            }
        }
    }

    private fun notifyListeners(snapshot: MicrophoneStateSnapshot) {
        for (listener in listeners) {
            listener(snapshot)
        }
    }
}
