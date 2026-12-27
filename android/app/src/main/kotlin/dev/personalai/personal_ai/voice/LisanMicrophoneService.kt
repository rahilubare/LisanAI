package dev.personalai.personal_ai.voice

import android.Manifest
import android.app.ForegroundServiceStartNotAllowedException
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioRecordingConfiguration
import android.media.MediaRecorder
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import dev.personalai.personal_ai.MainActivity
import dev.personalai.personal_ai.R
import java.util.Arrays
import java.util.UUID
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.max

/**
 * Phase 2A native Kotlin foreground microphone service for LisanAI.
 *
 * Guarantees & boundaries:
 * - Captures 16 kHz mono 16-bit PCM locally using [AudioRecord] strictly to
 *   verify live microphone capture and compute an instantaneous RMS level.
 * - Never saves, buffers, or transmits recorded audio. PCM buffers are zeroed
 *   on stop/release.
 * - Does not implement wake-word detection, STT, TTS, or automation yet.
 * - Uses `START_NOT_STICKY` and registers NO boot receiver so capture never
 *   restarts automatically after reboot or silent system kills.
 * - Releases [AudioRecord] immediately on Pause, Interruption, Error, Stop, or
 *   onDestroy to avoid holding the microphone unnecessarily.
 */
class LisanMicrophoneService : Service() {
    private val serviceOwnerId: String = UUID.randomUUID().toString()
    private val isCapturing = AtomicBoolean(false)
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var captureThread: Thread? = null

    @Volatile
    private var audioRecord: AudioRecord? = null

    @Volatile
    private var activeSessionId: Int = AudioManager.AUDIO_SESSION_ID_GENERATE

    private var audioManager: AudioManager? = null
    private var recordingCallback: AudioManager.AudioRecordingCallback? = null
    private var isInForeground = false

    override fun onCreate() {
        super.onCreate()
        audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        ensureNotificationChannel()
        registerRecordingCallbackIfSupported()
        Log.i(TAG, "LisanMicrophoneService created (owner=$serviceOwnerId)")
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action ?: ACTION_START
        Log.i(TAG, "onStartCommand action=$action startId=$startId")

        when (action) {
            ACTION_START, ACTION_RESUME -> handleStartOrResume()
            ACTION_PAUSE -> handlePause()
            ACTION_STOP -> handleStop()
            else -> Log.w(TAG, "Ignoring unknown action: $action")
        }

        // Never auto-restart microphone capture silently after OS termination.
        return START_NOT_STICKY
    }

    private fun handleStartOrResume() {
        val micGranted = hasMicrophonePermission()
        val notifGranted = hasNotificationPermission()

        if (!micGranted) {
            Log.w(TAG, "RECORD_AUDIO permission missing; refusing to start foreground mic service.")
            updateState {
                it.copy(
                    status = MicrophoneServiceStatus.ERROR,
                    audioLevel = 0.0,
                    isServiceRunning = false,
                    microphonePermissionGranted = false,
                    notificationPermissionGranted = notifGranted,
                    errorCode = MicrophoneErrorCode.PERMISSION_DENIED,
                    errorMessage = "Microphone permission is required before listening can start.",
                )
            }
            stopServiceCleanly()
            return
        }

        val currentStatus = MicrophoneServiceController.currentSnapshot().status
        if (isCapturing.get() && currentStatus == MicrophoneServiceStatus.LISTENING) {
            Log.i(TAG, "Already listening; ignoring duplicate start request.")
            updateNotification(MicrophoneServiceController.currentSnapshot())
            return
        }

        val promoted = promoteToForeground(
            buildNotification(
                MicrophoneServiceController.currentSnapshot().copy(
                    status = MicrophoneServiceStatus.STARTING,
                    isServiceRunning = true,
                    microphonePermissionGranted = true,
                    notificationPermissionGranted = notifGranted,
                ),
            ),
        )
        if (!promoted) {
            stopServiceCleanly()
            return
        }

        if (!MicrophoneServiceController.tryAcquireCapture(serviceOwnerId)) {
            Log.w(TAG, "Another component already holds microphone capture ownership.")
            val snapshot = updateState {
                it.copy(
                    status = MicrophoneServiceStatus.ERROR,
                    audioLevel = 0.0,
                    isServiceRunning = isInForeground,
                    microphonePermissionGranted = true,
                    notificationPermissionGranted = notifGranted,
                    errorCode = MicrophoneErrorCode.ALREADY_CAPTURING,
                    errorMessage = "Microphone capture is already active in another instance.",
                )
            }
            updateNotification(snapshot)
            return
        }

        startAudioCaptureLoop(notifGranted)
    }

    private fun handlePause() {
        Log.i(TAG, "Pausing microphone capture and releasing AudioRecord.")
        stopAudioCaptureLoop()
        val snapshot = updateState {
            it.copy(
                status = MicrophoneServiceStatus.PAUSED,
                audioLevel = 0.0,
                isServiceRunning = true,
                microphonePermissionGranted = hasMicrophonePermission(),
                notificationPermissionGranted = hasNotificationPermission(),
                errorCode = MicrophoneErrorCode.NONE,
                errorMessage = null,
            )
        }
        if (isInForeground) {
            updateNotification(snapshot)
        } else {
            promoteToForeground(buildNotification(snapshot))
        }
    }

    private fun handleStop() {
        Log.i(TAG, "Stopping LisanMicrophoneService and releasing resources.")
        stopAudioCaptureLoop()
        updateState {
            it.copy(
                status = MicrophoneServiceStatus.STOPPED,
                audioLevel = 0.0,
                isServiceRunning = false,
                microphonePermissionGranted = hasMicrophonePermission(),
                notificationPermissionGranted = hasNotificationPermission(),
                errorCode = MicrophoneErrorCode.NONE,
                errorMessage = null,
            )
        }
        stopServiceCleanly()
    }

    private fun promoteToForeground(notification: Notification): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            isInForeground = true
            true
        } catch (e: SecurityException) {
            Log.e(TAG, "SecurityException starting microphone foreground service", e)
            updateState {
                it.copy(
                    status = MicrophoneServiceStatus.ERROR,
                    audioLevel = 0.0,
                    isServiceRunning = false,
                    microphonePermissionGranted = hasMicrophonePermission(),
                    notificationPermissionGranted = hasNotificationPermission(),
                    errorCode = MicrophoneErrorCode.PERMISSION_DENIED,
                    errorMessage = "Android blocked microphone foreground service start: ${e.message ?: "SecurityException"}",
                )
            }
            false
        } catch (e: Exception) {
            val isRestricted = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                e is ForegroundServiceStartNotAllowedException
            Log.e(TAG, "Failed to promote service to foreground (restricted=$isRestricted)", e)
            updateState {
                it.copy(
                    status = MicrophoneServiceStatus.ERROR,
                    audioLevel = 0.0,
                    isServiceRunning = false,
                    microphonePermissionGranted = hasMicrophonePermission(),
                    notificationPermissionGranted = hasNotificationPermission(),
                    errorCode = if (isRestricted) {
                        MicrophoneErrorCode.SERVICE_START_RESTRICTED
                    } else {
                        MicrophoneErrorCode.UNKNOWN
                    },
                    errorMessage = if (isRestricted) {
                        "Android restricted starting the microphone service from the background. Open LisanAI to start listening."
                    } else {
                        "Could not start microphone foreground service: ${e.message ?: e.javaClass.simpleName}"
                    },
                )
            }
            false
        }
    }

    private fun startAudioCaptureLoop(notifGranted: Boolean) {
        stopAudioCaptureLoop()

        val sampleRate = MicrophoneStateSnapshot.DEFAULT_SAMPLE_RATE_HZ
        val channelConfig = AudioFormat.CHANNEL_IN_MONO
        val encoding = AudioFormat.ENCODING_PCM_16BIT
        val minBufferBytes = AudioRecord.getMinBufferSize(sampleRate, channelConfig, encoding)

        if (minBufferBytes == AudioRecord.ERROR || minBufferBytes == AudioRecord.ERROR_BAD_VALUE || minBufferBytes <= 0) {
            MicrophoneServiceController.releaseCapture(serviceOwnerId)
            val snapshot = updateState {
                it.copy(
                    status = MicrophoneServiceStatus.ERROR,
                    audioLevel = 0.0,
                    isServiceRunning = isInForeground,
                    errorCode = MicrophoneErrorCode.AUDIO_INIT_FAILED,
                    errorMessage = "Device does not support 16 kHz mono PCM AudioRecord (code=$minBufferBytes).",
                )
            }
            updateNotification(snapshot)
            return
        }

        // Allocate comfortably above minimum buffer for smooth background reads (~200 ms+).
        val bufferSizeBytes = max(minBufferBytes * 2, (sampleRate / 5) * 2)
        val recorder: AudioRecord
        try {
            recorder = AudioRecord(
                MediaRecorder.AudioSource.VOICE_RECOGNITION,
                sampleRate,
                channelConfig,
                encoding,
                bufferSizeBytes,
            )
        } catch (e: SecurityException) {
            MicrophoneServiceController.releaseCapture(serviceOwnerId)
            val snapshot = updateState {
                it.copy(
                    status = MicrophoneServiceStatus.ERROR,
                    audioLevel = 0.0,
                    isServiceRunning = isInForeground,
                    microphonePermissionGranted = false,
                    errorCode = MicrophoneErrorCode.PERMISSION_DENIED,
                    errorMessage = "Microphone permission was denied while opening AudioRecord.",
                )
            }
            updateNotification(snapshot)
            return
        } catch (e: Exception) {
            MicrophoneServiceController.releaseCapture(serviceOwnerId)
            val snapshot = updateState {
                it.copy(
                    status = MicrophoneServiceStatus.ERROR,
                    audioLevel = 0.0,
                    isServiceRunning = isInForeground,
                    errorCode = MicrophoneErrorCode.AUDIO_INIT_FAILED,
                    errorMessage = "Failed to create AudioRecord: ${e.message ?: e.javaClass.simpleName}",
                )
            }
            updateNotification(snapshot)
            return
        }

        if (recorder.state != AudioRecord.STATE_INITIALIZED) {
            releaseAudioRecordSafely(recorder)
            MicrophoneServiceController.releaseCapture(serviceOwnerId)
            val snapshot = updateState {
                it.copy(
                    status = MicrophoneServiceStatus.ERROR,
                    audioLevel = 0.0,
                    isServiceRunning = isInForeground,
                    errorCode = MicrophoneErrorCode.AUDIO_INIT_FAILED,
                    errorMessage = "AudioRecord failed to initialize (microphone may be busy).",
                )
            }
            updateNotification(snapshot)
            return
        }

        try {
            recorder.startRecording()
        } catch (e: Exception) {
            releaseAudioRecordSafely(recorder)
            MicrophoneServiceController.releaseCapture(serviceOwnerId)
            val snapshot = updateState {
                it.copy(
                    status = MicrophoneServiceStatus.ERROR,
                    audioLevel = 0.0,
                    isServiceRunning = isInForeground,
                    errorCode = MicrophoneErrorCode.AUDIO_INIT_FAILED,
                    errorMessage = "Failed to start recording: ${e.message ?: e.javaClass.simpleName}",
                )
            }
            updateNotification(snapshot)
            return
        }

        if (recorder.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
            releaseAudioRecordSafely(recorder)
            MicrophoneServiceController.releaseCapture(serviceOwnerId)
            val snapshot = updateState {
                it.copy(
                    status = MicrophoneServiceStatus.ERROR,
                    audioLevel = 0.0,
                    isServiceRunning = isInForeground,
                    errorCode = MicrophoneErrorCode.AUDIO_INIT_FAILED,
                    errorMessage = "Microphone did not enter recording state (may be blocked or in use).",
                )
            }
            updateNotification(snapshot)
            return
        }

        audioRecord = recorder
        activeSessionId = recorder.audioSessionId
        isCapturing.set(true)

        val listeningSnapshot = updateState {
            it.copy(
                status = MicrophoneServiceStatus.LISTENING,
                audioLevel = 0.0,
                sampleRateHz = sampleRate,
                isServiceRunning = true,
                microphonePermissionGranted = true,
                notificationPermissionGranted = notifGranted,
                errorCode = MicrophoneErrorCode.NONE,
                errorMessage = null,
            )
        }
        updateNotification(listeningSnapshot)

        val readBufferShorts = ShortArray(READ_CHUNK_SAMPLES)
        captureThread = Thread({
            var lastEmitMs = 0L
            var totalFrames = MicrophoneServiceController.currentSnapshot().framesCaptured

            try {
                while (isCapturing.get()) {
                    val readCount = recorder.read(readBufferShorts, 0, readBufferShorts.size)
                    when {
                        readCount > 0 -> {
                            totalFrames += readCount
                            val now = System.currentTimeMillis()
                            if (now - lastEmitMs >= LEVEL_EMIT_INTERVAL_MS) {
                                lastEmitMs = now
                                val level = AudioLevelCalculator.computeNormalizedRms(
                                    readBufferShorts,
                                    readCount,
                                )
                                updateState {
                                    if (it.status != MicrophoneServiceStatus.LISTENING) {
                                        it
                                    } else {
                                        it.copy(
                                            audioLevel = level,
                                            framesCaptured = totalFrames,
                                        )
                                    }
                                }
                            }
                        }
                        readCount == 0 -> {
                            // No samples yet; avoid busy spinning.
                            Thread.sleep(10)
                        }
                        else -> {
                            if (!isCapturing.get()) break
                            Log.e(TAG, "AudioRecord.read returned error code=$readCount")
                            handleCaptureError(
                                MicrophoneErrorCode.AUDIO_READ_ERROR,
                                "Microphone read interrupted or failed (error code $readCount).",
                            )
                            break
                        }
                    }
                }
            } catch (_: InterruptedException) {
                Log.i(TAG, "Capture thread interrupted cleanly.")
            } catch (e: Exception) {
                if (isCapturing.get()) {
                    Log.e(TAG, "Unexpected error in audio capture loop", e)
                    handleCaptureError(
                        MicrophoneErrorCode.AUDIO_READ_ERROR,
                        "Unexpected microphone error: ${e.message ?: e.javaClass.simpleName}",
                    )
                }
            } finally {
                // Zero transient PCM buffer in memory before exit; never persist audio.
                Arrays.fill(readBufferShorts, 0.toShort())
                isCapturing.set(false)
                releaseAudioRecordSafely(recorder)
                if (audioRecord === recorder) {
                    audioRecord = null
                    activeSessionId = AudioManager.AUDIO_SESSION_ID_GENERATE
                }
                MicrophoneServiceController.releaseCapture(serviceOwnerId)
            }
        }, "LisanMicCapture").apply {
            isDaemon = true
            priority = Thread.NORM_PRIORITY
            start()
        }
    }

    private fun handleCaptureError(code: MicrophoneErrorCode, message: String) {
        isCapturing.set(false)
        val snapshot = updateState {
            it.copy(
                status = MicrophoneServiceStatus.ERROR,
                audioLevel = 0.0,
                isServiceRunning = isInForeground,
                errorCode = code,
                errorMessage = message,
            )
        }
        mainHandler.post {
            if (isInForeground) {
                updateNotification(snapshot)
            }
        }
    }

    private fun handleInterruption(message: String) {
        if (!isCapturing.get() &&
            MicrophoneServiceController.currentSnapshot().status != MicrophoneServiceStatus.LISTENING
        ) {
            return
        }
        Log.w(TAG, "Microphone interrupted: $message")
        stopAudioCaptureLoop()
        val snapshot = updateState {
            it.copy(
                status = MicrophoneServiceStatus.INTERRUPTED,
                audioLevel = 0.0,
                isServiceRunning = isInForeground,
                errorCode = MicrophoneErrorCode.AUDIO_INTERRUPTED,
                errorMessage = message,
            )
        }
        mainHandler.post {
            if (isInForeground) {
                updateNotification(snapshot)
            }
        }
    }

    private fun stopAudioCaptureLoop() {
        isCapturing.set(false)
        val thread = captureThread
        captureThread = null
        val recorder = audioRecord
        audioRecord = null
        activeSessionId = AudioManager.AUDIO_SESSION_ID_GENERATE

        if (recorder != null) {
            try {
                if (recorder.recordingState == AudioRecord.RECORDSTATE_RECORDING) {
                    recorder.stop()
                }
            } catch (e: Exception) {
                Log.w(TAG, "Ignoring AudioRecord.stop error during teardown: ${e.message}")
            }
        }

        if (thread != null && thread !== Thread.currentThread()) {
            thread.interrupt()
            try {
                thread.join(500)
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
            }
        }

        if (recorder != null) {
            releaseAudioRecordSafely(recorder)
        }

        MicrophoneServiceController.releaseCapture(serviceOwnerId)
    }

    private fun releaseAudioRecordSafely(recorder: AudioRecord) {
        try {
            if (recorder.recordingState == AudioRecord.RECORDSTATE_RECORDING) {
                recorder.stop()
            }
        } catch (_: Exception) {
            // Best-effort cleanup.
        }
        try {
            recorder.release()
        } catch (e: Exception) {
            Log.w(TAG, "Ignoring AudioRecord.release error: ${e.message}")
        }
    }

    private fun registerRecordingCallbackIfSupported() {
        val manager = audioManager ?: return
        val callback = object : AudioManager.AudioRecordingCallback() {
            override fun onRecordingConfigChanged(configs: List<AudioRecordingConfiguration>) {
                val sessionId = activeSessionId
                if (sessionId == AudioManager.AUDIO_SESSION_ID_GENERATE || !isCapturing.get()) {
                    return
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    val ours = configs.firstOrNull { it.clientAudioSessionId == sessionId }
                    if (ours != null && ours.isClientSilenced) {
                        handleInterruption(
                            "Microphone was silenced or claimed by another app (e.g. call or recorder). Tap Resume when free.",
                        )
                    }
                }
            }
        }
        recordingCallback = callback
        try {
            manager.registerAudioRecordingCallback(callback, mainHandler)
        } catch (e: Exception) {
            Log.w(TAG, "Could not register AudioRecordingCallback: ${e.message}")
        }
    }

    private fun unregisterRecordingCallback() {
        val manager = audioManager ?: return
        val callback = recordingCallback ?: return
        recordingCallback = null
        try {
            manager.unregisterAudioRecordingCallback(callback)
        } catch (_: Exception) {
            // Best-effort cleanup.
        }
    }

    private fun stopServiceCleanly() {
        isInForeground = false
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (e: Exception) {
            Log.w(TAG, "Ignoring stopForeground error: ${e.message}")
        }
        stopSelf()
    }

    override fun onDestroy() {
        Log.i(TAG, "LisanMicrophoneService destroyed; ensuring microphone is released.")
        unregisterRecordingCallback()
        stopAudioCaptureLoop()
        val prev = MicrophoneServiceController.currentSnapshot()
        if (prev.status != MicrophoneServiceStatus.ERROR) {
            updateState {
                it.copy(
                    status = MicrophoneServiceStatus.STOPPED,
                    audioLevel = 0.0,
                    isServiceRunning = false,
                    microphonePermissionGranted = hasMicrophonePermission(),
                    notificationPermissionGranted = hasNotificationPermission(),
                )
            }
        } else {
            updateState { it.copy(isServiceRunning = false, audioLevel = 0.0) }
        }
        isInForeground = false
        super.onDestroy()
    }

    private fun ensureNotificationChannel() {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return
        val channel = NotificationChannel(
            NOTIFICATION_CHANNEL_ID,
            "LisanAI Microphone Service",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "Persistent status and controls while local microphone capture is active."
            setShowBadge(false)
            enableLights(false)
            enableVibration(false)
            setSound(null, null)
        }
        manager.createNotificationChannel(channel)
    }

    private fun buildNotification(snapshot: MicrophoneStateSnapshot): Notification {
        val openAppIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val contentPendingIntent = PendingIntent.getActivity(
            this,
            REQ_OPEN_APP,
            openAppIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        val (title, body) = when (snapshot.status) {
            MicrophoneServiceStatus.STARTING ->
                "LisanAI • Starting Microphone" to "Initializing local 16 kHz capture…"
            MicrophoneServiceStatus.LISTENING ->
                "LisanAI • Listening Locally" to "Microphone active • audio is not saved or sent."
            MicrophoneServiceStatus.PAUSED ->
                "LisanAI • Paused" to "Microphone released • tap Start to resume."
            MicrophoneServiceStatus.INTERRUPTED ->
                "LisanAI • Interrupted" to (snapshot.errorMessage ?: "Another app used the microphone.")
            MicrophoneServiceStatus.ERROR ->
                "LisanAI • Microphone Error" to (snapshot.errorMessage ?: "Tap Start to retry or Stop.")
            MicrophoneServiceStatus.STOPPED ->
                "LisanAI • Stopped" to "Microphone inactive."
        }

        val builder = NotificationCompat.Builder(this, NOTIFICATION_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_mic_notification)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setContentIntent(contentPendingIntent)
            .setOngoing(snapshot.isServiceRunning)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
        }

        // Action buttons: Start / Pause / Stop
        if (snapshot.status == MicrophoneServiceStatus.LISTENING ||
            snapshot.status == MicrophoneServiceStatus.STARTING
        ) {
            builder.addAction(
                0,
                "Pause",
                serviceActionPendingIntent(ACTION_PAUSE, REQ_PAUSE),
            )
        } else {
            builder.addAction(
                0,
                "Start",
                serviceActionPendingIntent(ACTION_RESUME, REQ_RESUME),
            )
        }

        builder.addAction(
            0,
            "Stop",
            serviceActionPendingIntent(ACTION_STOP, REQ_STOP),
        )

        return builder.build()
    }

    private fun serviceActionPendingIntent(action: String, requestCode: Int): PendingIntent {
        val intent = Intent(this, LisanMicrophoneService::class.java).apply {
            this.action = action
        }
        return PendingIntent.getService(
            this,
            requestCode,
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    private fun updateNotification(snapshot: MicrophoneStateSnapshot) {
        if (!hasNotificationPermission()) {
            // Avoid spamming NotificationManager when POST_NOTIFICATIONS is denied on API 33+.
            return
        }
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return
        try {
            manager.notify(NOTIFICATION_ID, buildNotification(snapshot))
        } catch (e: SecurityException) {
            Log.w(TAG, "Notification permission denied while updating notification: ${e.message}")
        }
    }

    private fun hasMicrophonePermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.RECORD_AUDIO,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun updateState(
        transform: (MicrophoneStateSnapshot) -> MicrophoneStateSnapshot,
    ): MicrophoneStateSnapshot = MicrophoneServiceController.update(transform)

    companion object {
        private const val TAG = "LisanMicService"
        private const val NOTIFICATION_CHANNEL_ID = "lisan_microphone_service_channel"
        private const val NOTIFICATION_ID = 2001

        private const val REQ_OPEN_APP = 100
        private const val REQ_RESUME = 101
        private const val REQ_PAUSE = 102
        private const val REQ_STOP = 103

        // 16 kHz mono: 1600 samples = 100 ms read chunk.
        private const val READ_CHUNK_SAMPLES = 1600
        private const val LEVEL_EMIT_INTERVAL_MS = 220L

        const val ACTION_START = "dev.personalai.personal_ai.action.MIC_START"
        const val ACTION_RESUME = "dev.personalai.personal_ai.action.MIC_RESUME"
        const val ACTION_PAUSE = "dev.personalai.personal_ai.action.MIC_PAUSE"
        const val ACTION_STOP = "dev.personalai.personal_ai.action.MIC_STOP"

        fun createIntent(context: Context, action: String): Intent {
            return Intent(context, LisanMicrophoneService::class.java).apply {
                this.action = action
            }
        }
    }
}
