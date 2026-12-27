# Permissions Documentation (Phase 2A)

LisanAI / Personal AI follows a **minimal-permission, local-first policy**. Permissions are added only in the phase that requires them.

## Phase 1 Permissions (Retained)

| Permission / Flag | Purpose | Used Offline? |
|---|---|---|
| `android.permission.INTERNET` | User-initiated HTTPS downloads of verified GGUF model weights from HuggingFace. Never used for prompts, telemetry, or cloud LLMs. | Not needed after download |
| `android.permission.ACCESS_NETWORK_STATE` | Shows honest Online / Offline status before downloading models. | Yes |
| `android:allowBackup="false"` | Prevents Android cloud backup from uploading local SQLite history. | Privacy safeguard |
| `android:fullBackupContent="false"` | Disables legacy full backups of private app data and downloaded models. | Privacy safeguard |
| `android:usesCleartextTraffic="false"` | Blocks unencrypted HTTP traffic; enforces HTTPS for model downloads. | Security safeguard |
| `android:largeHeap="true"` | Extra heap headroom for local quantized LLM initialization. | Yes |

## Phase 2A New Permissions (Foreground Microphone Service)

| Permission / Service Declaration | Type | Why It Is Required |
|---|---|---|
| `android.permission.RECORD_AUDIO` | Runtime (dangerous) | Required to open `AudioRecord` (16 kHz mono 16-bit PCM) and required by Android 14+ to start a `microphone` foreground service. Audio is processed locally in RAM to compute instantaneous RMS level only — **never saved, logged, or transmitted**. |
| `android.permission.FOREGROUND_SERVICE` | Normal | Required on Android 9+ (API 28+) to run a foreground service (`LisanMicrophoneService`). |
| `android.permission.FOREGROUND_SERVICE_MICROPHONE` | Normal (API 34+) | Required on Android 14+ (target SDK 36) to declare `android:foregroundServiceType="microphone"`. |
| `android.permission.POST_NOTIFICATIONS` | Runtime (Android 13+) | Required to display the persistent notification with **Start**, **Pause**, and **Stop** buttons while listening. If denied, Flutter displays a warning that controls may be hidden by Android/HyperOS. |
| `service .voice.LisanMicrophoneService` | `exported="false"`, `stopWithTask="false"`, `foregroundServiceType="microphone"` | Runs only after explicit user interaction while the app is visible. Cannot be started by other apps. Uses `START_NOT_STICKY`. |

## Explicitly NOT Requested in Phase 2A

- `RECEIVE_BOOT_COMPLETED` — **No automatic microphone startup after reboot.**
- `READ_PHONE_STATE` — Interruption detection uses `AudioManager.AudioRecordingCallback` instead.
- `WAKE_LOCK` — Omitted until real-device Phase 2A lock-screen testing proves whether it is needed.
- `READ_CONTACTS`, `CALL_PHONE`, `BIND_NOTIFICATION_LISTENER_SERVICE`, `SET_ALARM`, `SCHEDULE_EXACT_ALARM`, Bluetooth/Wi-Fi permissions, Gmail OAuth.

## Known Android / HyperOS Limitations

- **No immunity from OS termination:** Neither standard Android nor Xiaomi HyperOS guarantees that a foreground service survives aggressive battery savers, memory pressure, "Force stop", or manufacturer task killers indefinitely.
- **Lock-screen & background starts:** Starting a `microphone` foreground service from the background is blocked on Android 12+/14+ (`ForegroundServiceStartNotAllowedException`). The user must start listening from the visible app.
- **Audio sharing/interruption:** Incoming phone calls, camera video recording, or voice recorders may silence `AudioRecord`; `LisanMicrophoneService` transitions to `Interrupted` and releases capture cleanly.
