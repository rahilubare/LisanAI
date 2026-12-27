enum MicrophoneServiceStatus {
  stopped,
  starting,
  listening,
  paused,
  interrupted,
  error;

  static MicrophoneServiceStatus fromWire(String? value) {
    return switch (value) {
      'starting' => MicrophoneServiceStatus.starting,
      'listening' => MicrophoneServiceStatus.listening,
      'paused' => MicrophoneServiceStatus.paused,
      'interrupted' => MicrophoneServiceStatus.interrupted,
      'error' => MicrophoneServiceStatus.error,
      _ => MicrophoneServiceStatus.stopped,
    };
  }

  String get label => switch (this) {
        MicrophoneServiceStatus.stopped => 'Stopped',
        MicrophoneServiceStatus.starting => 'Starting…',
        MicrophoneServiceStatus.listening => 'Listening Locally',
        MicrophoneServiceStatus.paused => 'Paused',
        MicrophoneServiceStatus.interrupted => 'Interrupted',
        MicrophoneServiceStatus.error => 'Error',
      };

  bool get isActiveOrPaused =>
      this == MicrophoneServiceStatus.starting ||
      this == MicrophoneServiceStatus.listening ||
      this == MicrophoneServiceStatus.paused ||
      this == MicrophoneServiceStatus.interrupted;
}

class MicrophoneStateSnapshot {
  final MicrophoneServiceStatus status;
  final double audioLevel;
  final int framesCaptured;
  final int sampleRateHz;
  final bool isServiceRunning;
  final bool microphonePermissionGranted;
  final bool notificationPermissionGranted;
  final String errorCode;
  final String? errorMessage;
  final int updatedAtMs;

  const MicrophoneStateSnapshot({
    this.status = MicrophoneServiceStatus.stopped,
    this.audioLevel = 0.0,
    this.framesCaptured = 0,
    this.sampleRateHz = 16000,
    this.isServiceRunning = false,
    this.microphonePermissionGranted = false,
    this.notificationPermissionGranted = true,
    this.errorCode = 'none',
    this.errorMessage,
    this.updatedAtMs = 0,
  });

  bool get hasError =>
      status == MicrophoneServiceStatus.error ||
      (errorCode != 'none' && errorMessage != null);

  bool get isListening => status == MicrophoneServiceStatus.listening;
  bool get isPaused => status == MicrophoneServiceStatus.paused;
  bool get isInterrupted => status == MicrophoneServiceStatus.interrupted;

  MicrophoneStateSnapshot copyWith({
    MicrophoneServiceStatus? status,
    double? audioLevel,
    int? framesCaptured,
    int? sampleRateHz,
    bool? isServiceRunning,
    bool? microphonePermissionGranted,
    bool? notificationPermissionGranted,
    String? errorCode,
    String? errorMessage,
    int? updatedAtMs,
  }) {
    return MicrophoneStateSnapshot(
      status: status ?? this.status,
      audioLevel: audioLevel ?? this.audioLevel,
      framesCaptured: framesCaptured ?? this.framesCaptured,
      sampleRateHz: sampleRateHz ?? this.sampleRateHz,
      isServiceRunning: isServiceRunning ?? this.isServiceRunning,
      microphonePermissionGranted:
          microphonePermissionGranted ?? this.microphonePermissionGranted,
      notificationPermissionGranted:
          notificationPermissionGranted ?? this.notificationPermissionGranted,
      errorCode: errorCode ?? this.errorCode,
      errorMessage: errorMessage ?? this.errorMessage,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  factory MicrophoneStateSnapshot.fromMap(Map<dynamic, dynamic> map) {
    return MicrophoneStateSnapshot(
      status: MicrophoneServiceStatus.fromWire(map['status'] as String?),
      audioLevel: ((map['audioLevel'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      framesCaptured: (map['framesCaptured'] as num?)?.toInt() ?? 0,
      sampleRateHz: (map['sampleRateHz'] as num?)?.toInt() ?? 16000,
      isServiceRunning: map['isServiceRunning'] as bool? ?? false,
      microphonePermissionGranted:
          map['microphonePermissionGranted'] as bool? ?? false,
      notificationPermissionGranted:
          map['notificationPermissionGranted'] as bool? ?? true,
      errorCode: map['errorCode'] as String? ?? 'none',
      errorMessage: map['errorMessage'] as String?,
      updatedAtMs: (map['updatedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class MicrophonePermissionResult {
  final bool microphoneGranted;
  final bool notificationGranted;
  final bool microphonePermanentlyDenied;
  final MicrophoneStateSnapshot snapshot;

  const MicrophonePermissionResult({
    required this.microphoneGranted,
    required this.notificationGranted,
    required this.microphonePermanentlyDenied,
    required this.snapshot,
  });

  factory MicrophonePermissionResult.fromMap(Map<dynamic, dynamic> map) {
    final snapMap = map['snapshot'] as Map<dynamic, dynamic>?;
    return MicrophonePermissionResult(
      microphoneGranted: map['microphoneGranted'] as bool? ?? false,
      notificationGranted: map['notificationGranted'] as bool? ?? true,
      microphonePermanentlyDenied:
          map['microphonePermanentlyDenied'] as bool? ?? false,
      snapshot: snapMap == null
          ? const MicrophoneStateSnapshot()
          : MicrophoneStateSnapshot.fromMap(snapMap),
    );
  }
}
