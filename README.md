# Personal AI — Private On-Device Android Assistant (Phase 1)

A local-first Android personal AI assistant built with **Flutter (Material 3)**, **Kotlin**, **SQLite**, and on-device **llama.cpp (`llamadart`)** inference — targeting the **POCO X7 Pro (ARM64 / Android / HyperOS)**.

Zero paid API keys. Zero cloud LLM fallbacks. Zero telemetry.

> Temporary app name: **Personal AI**. The assistant display name and future wake phrase (default `"Hey Assistant"`) are configurable in **Settings & Privacy**.

---

## Cactus SDK Audit (Why Phase 1 Uses `llamadart` / llama.cpp)

Before writing code, the official Cactus SDK repositories and Maven artifacts were verified (December 2026):

- `cactus-compute/cactus-flutter` (`cactus` 1.3.0 on pub.dev): **Archived read-only on July 24, 2026.**
- `cactus-compute/cactus-kotlin` (`com.cactuscompute:cactus-android:1.4.3-beta`): **Archived read-only on July 24, 2026.**
- **Critical compatibility bug (`cactus-compute/engine#795`):** `cactus-android:1.4.3-beta` fails to initialize currently published HuggingFace CACT model weights (`qwen3-0.6b-int4`, `gemma-3-270m-it-*`, `lfm2.5-350m-int4`) due to a weight header flag mismatch (`FLAG_INTERLEAVED = 1<<3` vs `FLAG_INTERLEAVED_4ROW = 1<<2`), and the AAR ships with a redacted Supabase catalog key.
- `cactus_dart` (`1.14.0`): Unverified third-party uploader wrapping older Cactus v1.14.0 native libraries.

**Phase 1 Engineering Decision:**
We isolated inference behind the clean `LocalAIService` interface and implemented it using **`llamadart` 0.37.0** (actively maintained, MIT license, verified publisher `leehack.com`, zero telemetry, zero cloud fallback, runs standard GGUF models on Android ARM64 via `llama.cpp`). A native Kotlin `dev.personalai/cactus_bridge` channel (`CactusBridgeChannel.kt`) is reserved so Cactus v2+/v4+ can be swapped in later if upstream ships a compatible Android AAR.

See [docs/CACTUS_AUDIT.md](docs/CACTUS_AUDIT.md) for full details.

---

## Phase 1 Implemented Features

- **Dark futuristic Material 3 UI** with cyan/blue accents and a battery-conscious animated central `VoiceOrb`.
- **On-device local LLM inference** via `llama.cpp` (`llamadart 0.37.0`, CPU-first ARM64, `useMmap: true`).
- **Verified model catalog** (official HuggingFace GGUF URLs with pinned byte sizes & SHA-256 digests):
  - `Qwen3-0.6B-Q4_K_M.gguf` (~378 MB, recommended starter model, thinking disabled by default for fast direct replies)
  - `qwen2.5-0.5b-instruct-q4_k_m.gguf` (~469 MB, official Qwen release)
  - `qwen2.5-1.5b-instruct-q4_k_m.gguf` (~1.04 GB, balanced option for ≥6 GB RAM devices like POCO X7 Pro)
- **Resumable model downloads & integrity checks:** Streams to `.part`, supports HTTP `Range` resume, verifies exact byte size and SHA-256 before registering in SQLite, rejects/deletes corrupted files.
- **Offline streaming chat** with live tokens/sec & TTFT metrics, cancel generation button, copy-to-clipboard.
- **Persistent SQLite storage** (`personal_ai_local.db`): conversations, messages, local key-value memory preferences, verified model registry. Delete individual chats or wipe all history.
- **Dynamic hardware & RAM profiling (Kotlin):** `DeviceInfoChannel.kt` reads live `ActivityManager.MemoryInfo`, CPU cores, ABI, free storage, Android/HyperOS info, and online/offline network status (no hardcoded RAM assumptions).
- **Memory safety:** Idle auto-unload timer + Android `onTrimMemory` & Flutter `didHaveMemoryPressure` auto-unload.
- **HyperOS / POCO X7 Pro guidance:** One-tap links to Android Battery Optimization & App Info settings.
- **Phase 2–4 clean interfaces:** `WakeWordService`, `SpeechService`, `AssistantOrchestrator`, `AndroidAutomationService`, `EmailService` defined as typed contracts (no fake mocks wired into UI).

---

## Project Layout

```text
lib/
  main.dart
  app/app.dart
  theme/app_theme.dart
  models/
    assistant_models.dart
    conversation_models.dart
  database/
    local_database.dart
  services/
    local_ai_service.dart
    llama_cpp_ai_service.dart
    memory_service.dart
    settings_service.dart
    device_info_channel.dart
    future_service_interfaces.dart
  providers/
    assistant_provider.dart
  widgets/
    voice_orb.dart
    message_bubble.dart
    model_status_banner.dart
    conversation_drawer.dart
  screens/
    home_screen.dart
    models_screen.dart
    settings_screen.dart

android/app/src/main/kotlin/dev/personalai/personal_ai/
  MainActivity.kt
  ai/CactusBridgeChannel.kt
  services/DeviceInfoChannel.kt
  voice/          (reserved for Phase 2: Sherpa-ONNX + TTS)
  automation/     (reserved for Phase 3: intents, contacts, alarms, notifications)
  communication/  (reserved for Phase 4: Gmail OAuth, WhatsApp intents)
```

---

## Build & Run Instructions

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug --target-platform android-arm64
```

Output debug APK:
`build/app/outputs/flutter-apk/app-debug.apk`

> **Emulator note:** `android/app/build.gradle.kts` filters native ABIs to `arm64-v8a` for POCO X7 Pro / real ARM64 phones. For an x86_64 desktop emulator, add `"x86_64"` to `abiFilters`.

---

## Verifying Offline Inference (POCO X7 Pro Benchmark Plan)

1. Install `app-debug.apk` on the POCO X7 Pro.
2. Open **Models** → tap **Download** on **Qwen3 0.6B Instruct** (or **Qwen2.5 1.5B Instruct** on 8/12 GB RAM).
3. Wait for download + automatic **SHA-256 verification**.
4. Tap **Load Offline** and record:
   - Cold app start time
   - Model load time (`mmap`)
   - Available RAM delta shown on the Models screen
5. Turn **Airplane Mode ON**.
6. Send a prompt and confirm streaming reply, **TTFT (ms)**, and **tok/s** metrics.
7. Force-close and reopen the app (still in Airplane Mode) to verify SQLite conversation persistence.

---

## Permissions

See [docs/PERMISSIONS.md](docs/PERMISSIONS.md). Phase 1 declares only `INTERNET` and `ACCESS_NETWORK_STATE` (strictly for user-initiated model downloads and offline status detection) with `allowBackup="false"` and `usesCleartextTraffic="false"`.

---

## Roadmap

- **Phase 1 (Complete):** Flutter UI, verified GGUF download + SHA-256, `llama.cpp` offline chat, SQLite persistence, device RAM profiling, APK build.
- **Phase 2 (Next):** Offline Sherpa-ONNX STT + configurable wake word (`"Hey Assistant"` / `"Hey Lisan"`), Android `TextToSpeech`, foreground microphone service.
- **Phase 3:** Contacts lookup, phone calls, app launcher, alarms/reminders, `NotificationListenerService`.
- **Phase 4:** Optional Gmail OAuth/API + local summarization, supported WhatsApp compose/share intents, explicit confirmation workflow.
- **Phase 5:** Memory recall tools, HyperOS background tuning, full POCO X7 Pro benchmarks.
