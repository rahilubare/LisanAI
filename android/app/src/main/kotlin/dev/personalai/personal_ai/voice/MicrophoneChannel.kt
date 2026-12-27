package dev.personalai.personal_ai.voice

import android.Manifest
import android.app.Activity
import android.app.ForegroundServiceStartNotAllowedException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Flutter platform bridge for [LisanMicrophoneService].
 *
 * Channels:
 * - MethodChannel `dev.personalai/microphone` for commands & permissions.
 * - EventChannel `dev.personalai/microphone_events` for live service snapshots.
 */
class MicrophoneChannel(
    private val activity: Activity,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var eventSink: EventChannel.EventSink? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var isActivityVisible: Boolean = false

    private val stateListener: (MicrophoneStateSnapshot) -> Unit = { snapshot ->
        mainHandler.post {
            eventSink?.success(snapshot.toMap())
        }
    }

    fun register(messenger: BinaryMessenger) {
        methodChannel = MethodChannel(messenger, METHOD_CHANNEL).also {
            it.setMethodCallHandler(this)
        }
        eventChannel = EventChannel(messenger, EVENT_CHANNEL).also {
            it.setStreamHandler(this)
        }
        MicrophoneServiceController.addListener(stateListener)
        syncPermissionState()
    }

    fun unregister() {
        MicrophoneServiceController.removeListener(stateListener)
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
        eventChannel?.setStreamHandler(null)
        eventChannel = null
        eventSink = null
        pendingPermissionResult = null
    }

    fun setActivityVisible(visible: Boolean) {
        isActivityVisible = visible
        if (visible) {
            syncPermissionState()
        }
    }

    fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != PERMISSION_REQUEST_CODE) return false

        val pending = pendingPermissionResult
        pendingPermissionResult = null

        val micGranted = hasMicrophonePermission()
        val notifGranted = hasNotificationPermission()
        val micPermanentlyDenied = !micGranted &&
            !ActivityCompat.shouldShowRequestPermissionRationale(
                activity,
                Manifest.permission.RECORD_AUDIO,
            )

        val snapshot = syncPermissionState()
        pending?.success(
            mapOf(
                "microphoneGranted" to micGranted,
                "notificationGranted" to notifGranted,
                "microphonePermanentlyDenied" to micPermanentlyDenied,
                "snapshot" to snapshot.toMap(),
            ),
        )
        return true
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        events?.success(syncPermissionState().toMap())
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getStatus" -> result.success(syncPermissionState().toMap())
            "requestPermissions" -> handleRequestPermissions(result)
            "startListening" -> handleStartListening(result)
            "pauseListening" -> handlePauseListening(result)
            "resumeListening" -> handleResumeListening(result)
            "stopListening" -> handleStopListening(result)
            "openAppSettings" -> handleOpenAppSettings(result)
            else -> result.notImplemented()
        }
    }

    private fun handleRequestPermissions(result: MethodChannel.Result) {
        val micGranted = hasMicrophonePermission()
        val notifGranted = hasNotificationPermission()

        val permissionsToRequest = mutableListOf<String>()
        if (!micGranted) {
            permissionsToRequest.add(Manifest.permission.RECORD_AUDIO)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && !notifGranted) {
            permissionsToRequest.add(Manifest.permission.POST_NOTIFICATIONS)
        }

        if (permissionsToRequest.isEmpty()) {
            val snapshot = syncPermissionState()
            result.success(
                mapOf(
                    "microphoneGranted" to true,
                    "notificationGranted" to true,
                    "microphonePermanentlyDenied" to false,
                    "snapshot" to snapshot.toMap(),
                ),
            )
            return
        }

        if (pendingPermissionResult != null) {
            result.error(
                "PERMISSION_REQUEST_IN_PROGRESS",
                "A permission prompt is already open.",
                null,
            )
            return
        }

        pendingPermissionResult = result
        ActivityCompat.requestPermissions(
            activity,
            permissionsToRequest.toTypedArray(),
            PERMISSION_REQUEST_CODE,
        )
    }

    private fun handleStartListening(result: MethodChannel.Result) {
        if (!isActivityVisible) {
            val snapshot = MicrophoneServiceController.update {
                it.copy(
                    status = MicrophoneServiceStatus.ERROR,
                    errorCode = MicrophoneErrorCode.APP_NOT_VISIBLE,
                    errorMessage = "Open LisanAI visibly before starting the microphone service.",
                    microphonePermissionGranted = hasMicrophonePermission(),
                    notificationPermissionGranted = hasNotificationPermission(),
                )
            }
            result.success(snapshot.toMap())
            return
        }

        if (!hasMicrophonePermission()) {
            val permanentlyDenied = !ActivityCompat.shouldShowRequestPermissionRationale(
                activity,
                Manifest.permission.RECORD_AUDIO,
            )
            val snapshot = MicrophoneServiceController.update {
                it.copy(
                    status = MicrophoneServiceStatus.ERROR,
                    errorCode = if (permanentlyDenied) {
                        MicrophoneErrorCode.PERMISSION_PERMANENTLY_DENIED
                    } else {
                        MicrophoneErrorCode.PERMISSION_DENIED
                    },
                    errorMessage = if (permanentlyDenied) {
                        "Microphone permission is denied. Enable it in App Info → Permissions."
                    } else {
                        "Grant microphone permission to start listening."
                    },
                    microphonePermissionGranted = false,
                    notificationPermissionGranted = hasNotificationPermission(),
                )
            }
            result.success(snapshot.toMap())
            return
        }

        startServiceAction(LisanMicrophoneService.ACTION_START, result)
    }

    private fun handlePauseListening(result: MethodChannel.Result) {
        val current = MicrophoneServiceController.currentSnapshot()
        if (!current.isServiceRunning) {
            result.success(syncPermissionState().toMap())
            return
        }
        try {
            activity.startService(
                LisanMicrophoneService.createIntent(activity, LisanMicrophoneService.ACTION_PAUSE),
            )
            result.success(MicrophoneServiceController.currentSnapshot().toMap())
        } catch (e: Exception) {
            Log.e(TAG, "Failed to send PAUSE intent", e)
            result.error("PAUSE_FAILED", e.message, null)
        }
    }

    private fun handleResumeListening(result: MethodChannel.Result) {
        val current = MicrophoneServiceController.currentSnapshot()
        if (!current.isServiceRunning) {
            handleStartListening(result)
            return
        }
        if (!hasMicrophonePermission()) {
            handleStartListening(result)
            return
        }
        startServiceAction(LisanMicrophoneService.ACTION_RESUME, result)
    }

    private fun handleStopListening(result: MethodChannel.Result) {
        try {
            val intent = LisanMicrophoneService.createIntent(
                activity,
                LisanMicrophoneService.ACTION_STOP,
            )
            activity.stopService(intent)
        } catch (e: Exception) {
            Log.w(TAG, "Ignoring stopService error: ${e.message}")
        }
        val snapshot = MicrophoneServiceController.update {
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
        result.success(snapshot.toMap())
    }

    private fun startServiceAction(action: String, result: MethodChannel.Result) {
        try {
            val intent = LisanMicrophoneService.createIntent(activity, action)
            ContextCompat.startForegroundService(activity, intent)
            val snapshot = MicrophoneServiceController.update {
                it.copy(
                    status = MicrophoneServiceStatus.STARTING,
                    isServiceRunning = true,
                    microphonePermissionGranted = true,
                    notificationPermissionGranted = hasNotificationPermission(),
                    errorCode = MicrophoneErrorCode.NONE,
                    errorMessage = null,
                )
            }
            result.success(snapshot.toMap())
        } catch (e: Exception) {
            val restricted = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                e is ForegroundServiceStartNotAllowedException
            Log.e(TAG, "Failed to start foreground service (restricted=$restricted)", e)
            val snapshot = MicrophoneServiceController.update {
                it.copy(
                    status = MicrophoneServiceStatus.ERROR,
                    audioLevel = 0.0,
                    isServiceRunning = false,
                    microphonePermissionGranted = hasMicrophonePermission(),
                    notificationPermissionGranted = hasNotificationPermission(),
                    errorCode = if (restricted) {
                        MicrophoneErrorCode.SERVICE_START_RESTRICTED
                    } else if (e is SecurityException) {
                        MicrophoneErrorCode.PERMISSION_DENIED
                    } else {
                        MicrophoneErrorCode.UNKNOWN
                    },
                    errorMessage = "Could not start microphone service: ${e.message ?: e.javaClass.simpleName}",
                )
            }
            result.success(snapshot.toMap())
        }
    }

    private fun handleOpenAppSettings(result: MethodChannel.Result) {
        try {
            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.fromParts("package", activity.packageName, null)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            activity.startActivity(intent)
            result.success(true)
        } catch (e: Exception) {
            result.error("SETTINGS_ERROR", e.message, null)
        }
    }

    private fun syncPermissionState(): MicrophoneStateSnapshot {
        val micGranted = hasMicrophonePermission()
        val notifGranted = hasNotificationPermission()
        return MicrophoneServiceController.update {
            it.copy(
                microphonePermissionGranted = micGranted,
                notificationPermissionGranted = notifGranted,
            )
        }
    }

    private fun hasMicrophonePermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            activity,
            Manifest.permission.RECORD_AUDIO,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return ContextCompat.checkSelfPermission(
            activity,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED
    }

    companion object {
        private const val TAG = "MicrophoneChannel"
        private const val PERMISSION_REQUEST_CODE = 2101
        const val METHOD_CHANNEL = "dev.personalai/microphone"
        const val EVENT_CHANNEL = "dev.personalai/microphone_events"
    }
}
