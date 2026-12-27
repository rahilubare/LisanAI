package dev.personalai.personal_ai

import android.content.ComponentCallbacks2
import dev.personalai.personal_ai.ai.CactusBridgeChannel
import dev.personalai.personal_ai.services.DeviceInfoChannel
import dev.personalai.personal_ai.voice.MicrophoneChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var deviceInfoChannel: DeviceInfoChannel? = null
    private var cactusBridgeChannel: CactusBridgeChannel? = null
    private var microphoneChannel: MicrophoneChannel? = null
    private var isActivityResumed: Boolean = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        deviceInfoChannel = DeviceInfoChannel(applicationContext).also {
            it.register(messenger)
        }
        cactusBridgeChannel = CactusBridgeChannel().also {
            it.register(messenger)
        }
        microphoneChannel = MicrophoneChannel(this).also {
            it.register(messenger)
            it.setActivityVisible(isActivityResumed)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        microphoneChannel?.unregister()
        microphoneChannel = null
        deviceInfoChannel?.unregister()
        deviceInfoChannel = null
        cactusBridgeChannel?.unregister()
        cactusBridgeChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onResume() {
        super.onResume()
        isActivityResumed = true
        microphoneChannel?.setActivityVisible(true)
    }

    override fun onPause() {
        isActivityResumed = false
        microphoneChannel?.setActivityVisible(false)
        super.onPause()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        val handled = microphoneChannel?.onRequestPermissionsResult(
            requestCode,
            permissions,
            grantResults,
        ) ?: false
        if (!handled) {
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        }
    }

    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        if (level >= ComponentCallbacks2.TRIM_MEMORY_RUNNING_LOW) {
            deviceInfoChannel?.notifyMemoryPressure(level)
        }
    }
}
