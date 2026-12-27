import 'dart:async';

import 'package:flutter/services.dart';

import '../models/microphone_models.dart';

/// Contract for communicating with the native Kotlin foreground microphone
/// service (`LisanMicrophoneService`).
abstract class MicrophoneServiceClient {
  Stream<MicrophoneStateSnapshot> get stateStream;
  Future<MicrophoneStateSnapshot> getStatus();
  Future<MicrophonePermissionResult> requestPermissions();
  Future<MicrophoneStateSnapshot> startListening();
  Future<MicrophoneStateSnapshot> pauseListening();
  Future<MicrophoneStateSnapshot> resumeListening();
  Future<MicrophoneStateSnapshot> stopListening();
  Future<bool> openAppSettings();
}

class PlatformMicrophoneService implements MicrophoneServiceClient {
  static const MethodChannel _methodChannel =
      MethodChannel('dev.personalai/microphone');
  static const EventChannel _eventChannel =
      EventChannel('dev.personalai/microphone_events');

  Stream<MicrophoneStateSnapshot>? _cachedStream;

  @override
  Stream<MicrophoneStateSnapshot> get stateStream {
    return _cachedStream ??= _eventChannel
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map((event) =>
            MicrophoneStateSnapshot.fromMap(event as Map<dynamic, dynamic>))
        .handleError((_) {
      // Non-Android / missing plugin environments fall back to getStatus().
    });
  }

  @override
  Future<MicrophoneStateSnapshot> getStatus() async {
    try {
      final result =
          await _methodChannel.invokeMethod<Map<dynamic, dynamic>>('getStatus');
      if (result == null) return const MicrophoneStateSnapshot();
      return MicrophoneStateSnapshot.fromMap(result);
    } on MissingPluginException {
      return const MicrophoneStateSnapshot(
        status: MicrophoneServiceStatus.stopped,
        errorCode: 'unsupported_platform',
        errorMessage: 'Native microphone service is available on Android only.',
      );
    } on PlatformException catch (e) {
      return MicrophoneStateSnapshot(
        status: MicrophoneServiceStatus.error,
        errorCode: e.code,
        errorMessage: e.message ?? 'Could not read microphone service status.',
      );
    }
  }

  @override
  Future<MicrophonePermissionResult> requestPermissions() async {
    try {
      final result = await _methodChannel
          .invokeMethod<Map<dynamic, dynamic>>('requestPermissions');
      if (result == null) {
        return const MicrophonePermissionResult(
          microphoneGranted: false,
          notificationGranted: false,
          microphonePermanentlyDenied: false,
          snapshot: MicrophoneStateSnapshot(),
        );
      }
      return MicrophonePermissionResult.fromMap(result);
    } on MissingPluginException {
      return const MicrophonePermissionResult(
        microphoneGranted: false,
        notificationGranted: false,
        microphonePermanentlyDenied: false,
        snapshot: MicrophoneStateSnapshot(
          errorCode: 'unsupported_platform',
          errorMessage: 'Permissions are handled on Android devices.',
        ),
      );
    } on PlatformException catch (e) {
      return MicrophonePermissionResult(
        microphoneGranted: false,
        notificationGranted: false,
        microphonePermanentlyDenied: false,
        snapshot: MicrophoneStateSnapshot(
          status: MicrophoneServiceStatus.error,
          errorCode: e.code,
          errorMessage: e.message ?? 'Permission request failed.',
        ),
      );
    }
  }

  @override
  Future<MicrophoneStateSnapshot> startListening() =>
      _invokeCommand('startListening');

  @override
  Future<MicrophoneStateSnapshot> pauseListening() =>
      _invokeCommand('pauseListening');

  @override
  Future<MicrophoneStateSnapshot> resumeListening() =>
      _invokeCommand('resumeListening');

  @override
  Future<MicrophoneStateSnapshot> stopListening() =>
      _invokeCommand('stopListening');

  Future<MicrophoneStateSnapshot> _invokeCommand(String method) async {
    try {
      final result =
          await _methodChannel.invokeMethod<Map<dynamic, dynamic>>(method);
      if (result == null) return const MicrophoneStateSnapshot();
      return MicrophoneStateSnapshot.fromMap(result);
    } on MissingPluginException {
      return const MicrophoneStateSnapshot(
        status: MicrophoneServiceStatus.error,
        errorCode: 'unsupported_platform',
        errorMessage: 'Native microphone service requires Android.',
      );
    } on PlatformException catch (e) {
      return MicrophoneStateSnapshot(
        status: MicrophoneServiceStatus.error,
        errorCode: e.code,
        errorMessage: e.message ?? 'Microphone command "$method" failed.',
      );
    }
  }

  @override
  Future<bool> openAppSettings() async {
    try {
      return await _methodChannel.invokeMethod<bool>('openAppSettings') ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
