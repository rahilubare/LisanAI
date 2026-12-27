package dev.personalai.personal_ai.services

import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.os.StatFs
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Exposes live Android hardware, memory, network, and HyperOS/battery-settings
 * utilities to Flutter without hardcoding device RAM assumptions.
 */
class DeviceInfoChannel(private val context: Context) : MethodChannel.MethodCallHandler {
    private var channel: MethodChannel? = null

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, CHANNEL_NAME).also {
            it.setMethodCallHandler(this)
        }
    }

    fun unregister() {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    fun notifyMemoryPressure(level: Int) {
        channel?.invokeMethod(
            "onMemoryPressure",
            mapOf("level" to level),
        )
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getDeviceProfile" -> {
                try {
                    result.success(readDeviceProfile())
                } catch (e: Exception) {
                    result.error("DEVICE_PROFILE_ERROR", e.message, null)
                }
            }
            "isNetworkConnected" -> {
                try {
                    result.success(isNetworkConnected())
                } catch (e: Exception) {
                    result.error("NETWORK_CHECK_ERROR", e.message, null)
                }
            }
            "openAppSettings" -> {
                try {
                    val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                        data = Uri.fromParts("package", context.packageName, null)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    context.startActivity(intent)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("SETTINGS_ERROR", e.message, null)
                }
            }
            "openBatteryOptimizationSettings" -> {
                try {
                    val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    context.startActivity(intent)
                    result.success(true)
                } catch (_: Exception) {
                    // Fallback to app details settings when OEMs restrict the battery panel.
                    try {
                        val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                            data = Uri.fromParts("package", context.packageName, null)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        context.startActivity(fallback)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("BATTERY_SETTINGS_ERROR", e.message, null)
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun readDeviceProfile(): Map<String, Any> {
        val activityManager = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val memoryInfo = ActivityManager.MemoryInfo()
        activityManager.getMemoryInfo(memoryInfo)

        val statFs = StatFs(context.filesDir.absolutePath)
        val freeStorageBytes = statFs.availableBytes
        val totalStorageBytes = statFs.totalBytes

        val manufacturer = Build.MANUFACTURER ?: "unknown"
        val model = Build.MODEL ?: "unknown"
        val brand = Build.BRAND ?: "unknown"
        val isXiaomiOrPoco = listOf(manufacturer, brand, model).any {
            it.contains("xiaomi", ignoreCase = true) ||
                it.contains("poco", ignoreCase = true) ||
                it.contains("redmi", ignoreCase = true)
        }

        return mapOf(
            "totalRamBytes" to memoryInfo.totalMem,
            "availableRamBytes" to memoryInfo.availMem,
            "lowMemory" to memoryInfo.lowMemory,
            "lowMemoryThresholdBytes" to memoryInfo.threshold,
            "freeStorageBytes" to freeStorageBytes,
            "totalStorageBytes" to totalStorageBytes,
            "cpuCores" to Runtime.getRuntime().availableProcessors(),
            "supportedAbis" to Build.SUPPORTED_ABIS.toList(),
            "manufacturer" to manufacturer,
            "brand" to brand,
            "model" to model,
            "androidVersion" to (Build.VERSION.RELEASE ?: "unknown"),
            "sdkInt" to Build.VERSION.SDK_INT,
            "isXiaomiOrPoco" to isXiaomiOrPoco,
            "isOnline" to isNetworkConnected(),
        )
    }

    private fun isNetworkConnected(): Boolean {
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val network = cm.activeNetwork ?: return false
        val capabilities = cm.getNetworkCapabilities(network) ?: return false
        return capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
            capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
    }

    companion object {
        const val CHANNEL_NAME = "dev.personalai/device"
    }
}
