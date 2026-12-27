import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/microphone_models.dart';
import '../services/microphone_service.dart';

/// Manages live state and explicit user commands for the Phase 2A native
/// Kotlin foreground microphone service (`LisanMicrophoneService`).
class MicrophoneProvider extends ChangeNotifier {
  MicrophoneProvider({required this._client});

  final MicrophoneServiceClient _client;
  StreamSubscription<MicrophoneStateSnapshot>? _subscription;

  MicrophoneStateSnapshot _snapshot = const MicrophoneStateSnapshot();
  String? _notice;
  bool _busy = false;
  bool _microphonePermanentlyDenied = false;
  bool _bootstrapped = false;

  MicrophoneStateSnapshot get snapshot => _snapshot;
  MicrophoneServiceStatus get status => _snapshot.status;
  double get audioLevel => _snapshot.audioLevel;
  int get framesCaptured => _snapshot.framesCaptured;
  bool get isListening => _snapshot.isListening;
  bool get isPaused => _snapshot.isPaused;
  bool get isInterrupted => _snapshot.isInterrupted;
  bool get isServiceRunning => _snapshot.isServiceRunning;
  bool get microphoneGranted => _snapshot.microphonePermissionGranted;
  bool get notificationGranted => _snapshot.notificationPermissionGranted;
  bool get microphonePermanentlyDenied => _microphonePermanentlyDenied;
  bool get isBusy => _busy;
  String? get notice => _notice;
  String? get errorMessage => _snapshot.errorMessage;

  Future<void> bootstrap() async {
    if (_bootstrapped) return;
    _bootstrapped = true;

    await syncStatus();

    _subscription = _client.stateStream.listen(
      (next) {
        _snapshot = next;
        if (next.microphonePermissionGranted) {
          _microphonePermanentlyDenied = false;
        }
        if (next.status == MicrophoneServiceStatus.stopped &&
            next.errorCode == 'none') {
          _notice = null;
        }
        notifyListeners();
      },
      onError: (_) {
        // Keep last known snapshot; syncStatus() handles explicit failures.
      },
    );
  }

  /// Refreshes exact service state and permission flags (called on app resume).
  Future<void> syncStatus() async {
    final latest = await _client.getStatus();
    _snapshot = latest;
    if (latest.microphonePermissionGranted) {
      _microphonePermanentlyDenied = false;
    }
    notifyListeners();
  }

  /// Requests microphone (and API 33+ notification) permission, then starts
  /// the foreground microphone service only if RECORD_AUDIO is granted.
  Future<void> startListening() async {
    if (_busy) return;
    _busy = true;
    _notice = null;
    notifyListeners();

    try {
      if (!_snapshot.microphonePermissionGranted) {
        final perm = await _client.requestPermissions();
        _snapshot = perm.snapshot;
        _microphonePermanentlyDenied = perm.microphonePermanentlyDenied;

        if (!perm.microphoneGranted) {
          _snapshot = perm.snapshot.copyWith(
            status: MicrophoneServiceStatus.error,
            microphonePermissionGranted: false,
            notificationPermissionGranted: perm.notificationGranted,
            errorCode: perm.microphonePermanentlyDenied
                ? 'permission_permanently_denied'
                : 'permission_denied',
            errorMessage: perm.microphonePermanentlyDenied
                ? 'Microphone permission denied permanently. Enable it in App Info → Permissions.'
                : 'Microphone permission is required to start the foreground listening service.',
          );
          return;
        }

        if (!perm.notificationGranted) {
          _notice =
              'Notification permission is denied. The persistent notification and Pause/Stop controls may be hidden by Android/HyperOS.';
        }
      } else if (!_snapshot.notificationPermissionGranted) {
        _notice =
            'Notifications are disabled. Enable them in App Info to see Start/Pause/Stop controls in the shade.';
      }

      _snapshot = await _client.startListening();
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> pauseListening() async {
    if (_busy) return;
    _busy = true;
    notifyListeners();
    try {
      _snapshot = await _client.pauseListening();
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> resumeListening() async {
    if (_busy) return;
    _busy = true;
    _notice = null;
    notifyListeners();
    try {
      if (!_snapshot.microphonePermissionGranted) {
        await startListening();
        return;
      }
      _snapshot = await _client.resumeListening();
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> stopListening() async {
    if (_busy) return;
    _busy = true;
    _notice = null;
    notifyListeners();
    try {
      _snapshot = await _client.stopListening();
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> openAppSettings() => _client.openAppSettings();

  void clearNotice() {
    _notice = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
