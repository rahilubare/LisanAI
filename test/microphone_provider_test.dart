import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:personal_ai/models/microphone_models.dart';
import 'package:personal_ai/providers/microphone_provider.dart';
import 'package:personal_ai/services/microphone_service.dart';

class _FakeMicrophoneClient implements MicrophoneServiceClient {
  final StreamController<MicrophoneStateSnapshot> controller =
      StreamController<MicrophoneStateSnapshot>.broadcast();

  MicrophoneStateSnapshot current = const MicrophoneStateSnapshot();
  bool grantMic = true;
  bool grantNotif = true;
  bool permanentlyDenied = false;
  bool restrictStart = false;
  int startCalls = 0;
  int pauseCalls = 0;
  int resumeCalls = 0;
  int stopCalls = 0;

  @override
  Stream<MicrophoneStateSnapshot> get stateStream => controller.stream;

  @override
  Future<MicrophoneStateSnapshot> getStatus() async => current;

  @override
  Future<MicrophonePermissionResult> requestPermissions() async {
    current = current.copyWith(
      microphonePermissionGranted: grantMic,
      notificationPermissionGranted: grantNotif,
    );
    return MicrophonePermissionResult(
      microphoneGranted: grantMic,
      notificationGranted: grantNotif,
      microphonePermanentlyDenied: permanentlyDenied,
      snapshot: current,
    );
  }

  @override
  Future<MicrophoneStateSnapshot> startListening() async {
    startCalls += 1;
    if (restrictStart) {
      current = current.copyWith(
        status: MicrophoneServiceStatus.error,
        isServiceRunning: false,
        errorCode: 'service_start_restricted',
        errorMessage: 'Restricted from background.',
      );
      controller.add(current);
      return current;
    }
    current = current.copyWith(
      status: MicrophoneServiceStatus.listening,
      isServiceRunning: true,
      microphonePermissionGranted: true,
      errorCode: 'none',
      errorMessage: null,
    );
    controller.add(current);
    return current;
  }

  @override
  Future<MicrophoneStateSnapshot> pauseListening() async {
    pauseCalls += 1;
    current = current.copyWith(
      status: MicrophoneServiceStatus.paused,
      audioLevel: 0.0,
      isServiceRunning: true,
    );
    controller.add(current);
    return current;
  }

  @override
  Future<MicrophoneStateSnapshot> resumeListening() async {
    resumeCalls += 1;
    current = current.copyWith(
      status: MicrophoneServiceStatus.listening,
      isServiceRunning: true,
    );
    controller.add(current);
    return current;
  }

  @override
  Future<MicrophoneStateSnapshot> stopListening() async {
    stopCalls += 1;
    current = current.copyWith(
      status: MicrophoneServiceStatus.stopped,
      audioLevel: 0.0,
      isServiceRunning: false,
      errorCode: 'none',
      errorMessage: null,
    );
    controller.add(current);
    return current;
  }

  @override
  Future<bool> openAppSettings() async => true;

  void emit(MicrophoneStateSnapshot snap) {
    current = snap;
    controller.add(snap);
  }

  void dispose() => controller.close();
}

void main() {
  group('MicrophoneProvider', () {
    late _FakeMicrophoneClient client;
    late MicrophoneProvider provider;

    setUp(() {
      client = _FakeMicrophoneClient();
      provider = MicrophoneProvider(client: client);
    });

    tearDown(() {
      provider.dispose();
      client.dispose();
    });

    test('transitions cleanly across start, pause, resume, and stop', () async {
      await provider.bootstrap();
      expect(provider.status, MicrophoneServiceStatus.stopped);

      await provider.startListening();
      expect(provider.status, MicrophoneServiceStatus.listening);
      expect(provider.isServiceRunning, isTrue);
      expect(client.startCalls, 1);

      await provider.pauseListening();
      expect(provider.status, MicrophoneServiceStatus.paused);
      expect(provider.audioLevel, 0.0);
      expect(client.pauseCalls, 1);

      await provider.resumeListening();
      expect(provider.status, MicrophoneServiceStatus.listening);
      expect(client.resumeCalls, 1);

      await provider.stopListening();
      expect(provider.status, MicrophoneServiceStatus.stopped);
      expect(provider.isServiceRunning, isFalse);
      expect(client.stopCalls, 1);
    });

    test('refuses service start when microphone permission is denied', () async {
      client.grantMic = false;
      client.permanentlyDenied = true;
      await provider.bootstrap();

      await provider.startListening();
      expect(provider.status, MicrophoneServiceStatus.error);
      expect(provider.microphonePermanentlyDenied, isTrue);
      expect(client.startCalls, 0);
      expect(provider.errorMessage, contains('App Info'));
    });

    test('shows warning notice when notification permission is denied', () async {
      client.grantMic = true;
      client.grantNotif = false;
      await provider.bootstrap();

      await provider.startListening();
      expect(provider.status, MicrophoneServiceStatus.listening);
      expect(provider.notice, isNotNull);
      expect(provider.notice, contains('Notification permission'));
    });

    test('surfaces service startup restriction errors honestly', () async {
      client.restrictStart = true;
      await provider.bootstrap();

      await provider.startListening();
      expect(provider.status, MicrophoneServiceStatus.error);
      expect(provider.snapshot.errorCode, 'service_start_restricted');
    });

    test('syncStatus reflects stop triggered from notification while minimized',
        () async {
      await provider.bootstrap();
      await provider.startListening();
      expect(provider.isListening, isTrue);

      client.current = const MicrophoneStateSnapshot(
        status: MicrophoneServiceStatus.stopped,
        isServiceRunning: false,
        microphonePermissionGranted: true,
        notificationPermissionGranted: true,
      );
      await provider.syncStatus();
      expect(provider.status, MicrophoneServiceStatus.stopped);
      expect(provider.isServiceRunning, isFalse);
    });

    test('updates UI when native stream emits interruption event', () async {
      await provider.bootstrap();
      client.emit(
        const MicrophoneStateSnapshot(
          status: MicrophoneServiceStatus.interrupted,
          isServiceRunning: true,
          microphonePermissionGranted: true,
          errorCode: 'audio_interrupted',
          errorMessage: 'Microphone in use by another app.',
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(provider.status, MicrophoneServiceStatus.interrupted);
      expect(provider.errorMessage, contains('another app'));
    });
  });
}
