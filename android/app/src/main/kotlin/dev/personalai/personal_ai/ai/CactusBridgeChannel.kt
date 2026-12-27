package dev.personalai.personal_ai.ai

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Reserved native Kotlin MethodChannel contract for Cactus Compute Android engine.
 *
 * Compatibility audit (verified December 2026):
 * - github.com/cactus-compute/cactus-flutter was archived read-only on Jul 24, 2026.
 * - github.com/cactus-compute/cactus-kotlin was archived read-only on Jul 24, 2026.
 * - Maven artifact com.cactuscompute:cactus-android:1.4.3-beta cannot load currently
 *   published HuggingFace CACT model weights due to weight header flag mismatch
 *   (FLAG_INTERLEAVED vs FLAG_INTERLEAVED_4ROW; see cactus-compute/engine#795).
 *
 * Phase 1 uses llama.cpp via the actively maintained `llamadart` package (MIT, zero
 * telemetry, zero cloud fallback) behind the LocalAIService interface.
 *
 * When Cactus publishes a verified, maintained Android AAR or prebuilt libcactus_engine.so
 * matching HuggingFace weights, implement this channel's methods (initialize, downloadModel,
 * generateResponse, unloadModel, isModelReady) without changing the Flutter UI or database.
 */
class CactusBridgeChannel : MethodChannel.MethodCallHandler {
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

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getStatus" -> result.success(
                mapOf(
                    "available" to false,
                    "reason" to "cactus-kotlin and cactus-flutter were archived on Jul 24, 2026, " +
                        "and com.cactuscompute:cactus-android:1.4.3-beta fails to load current " +
                        "HuggingFace CACT weights (cactus-compute/engine#795). " +
                        "Phase 1 runs llama.cpp (GGUF) via llamadart instead.",
                    "referenceUrl" to "https://github.com/cactus-compute/engine/issues/795",
                ),
            )
            else -> result.error(
                "CACTUS_UNAVAILABLE",
                "Cactus Android AAR is archived/incompatible with current HF weights (#795). " +
                    "Use the active llama.cpp (llamadart) LocalAIService implementation.",
                null,
            )
        }
    }

    companion object {
        const val CHANNEL_NAME = "dev.personalai/cactus_bridge"
    }
}
