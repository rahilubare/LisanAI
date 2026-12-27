import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:personal_ai/app/app.dart';
import 'package:personal_ai/models/assistant_models.dart';
import 'package:personal_ai/models/conversation_models.dart';
import 'package:personal_ai/models/microphone_models.dart';
import 'package:personal_ai/providers/assistant_provider.dart';
import 'package:personal_ai/providers/microphone_provider.dart';
import 'package:personal_ai/services/device_info_channel.dart';
import 'package:personal_ai/services/local_ai_service.dart';
import 'package:personal_ai/services/memory_service.dart';
import 'package:personal_ai/services/microphone_service.dart';
import 'package:personal_ai/services/settings_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeLocalAIService implements LocalAIService {
  @override
  String get engineName => 'test-engine';
  @override
  String get engineVersionNote => 'test';
  @override
  String? get loadedModelId => null;
  @override
  bool isModelReady() => false;
  @override
  Future<ModelInstallStatus> getModelStatus(String modelId) async =>
      ModelInstallStatus.notDownloaded;
  @override
  Stream<ModelDownloadProgress> downloadModel(
    String modelId, {
    int? freeStorageBytes,
  }) =>
      const Stream.empty();
  @override
  void cancelDownload() {}
  @override
  Future<bool> verifyModelIntegrity(String modelId) async => false;
  @override
  Future<void> initialize({
    required String modelId,
    int? contextSize,
    int? threads,
  }) async {}
  @override
  Future<String> generateResponse({
    required List<ChatMessage> messages,
    required String systemPrompt,
    int maxTokens = 384,
    double temperature = 0.6,
  }) async =>
      'ok';
  @override
  Stream<GenerationChunk> generateResponseStream({
    required List<ChatMessage> messages,
    required String systemPrompt,
    int maxTokens = 384,
    double temperature = 0.6,
  }) =>
      const Stream.empty();
  @override
  void cancelGeneration() {}
  @override
  Future<void> unloadModel() async {}
  @override
  Future<void> deleteModel(String modelId) async {}
  @override
  Future<String> getModelsDirectoryPath() async => '/tmp/models';
}

class _InMemoryMemoryService implements MemoryService {
  final List<Conversation> _convs = [];
  final List<ChatMessage> _msgs = [];
  final List<MemoryEntry> _mems = [];

  @override
  Future<void> saveMemory({required String key, required String value}) async {
    final now = DateTime.now();
    _mems.add(MemoryEntry(
      id: key,
      key: key,
      value: value,
      createdAt: now,
      updatedAt: now,
    ));
  }

  @override
  Future<List<MemoryEntry>> retrieveMemory({String? query}) async => _mems;
  @override
  Future<void> deleteMemory(String id) async =>
      _mems.removeWhere((m) => m.id == id);
  @override
  Future<void> storeConversation(Conversation conversation) async =>
      _convs.add(conversation);
  @override
  Future<List<Conversation>> listConversations() async => _convs;
  @override
  Future<void> deleteConversation(String conversationId) async =>
      _convs.removeWhere((c) => c.id == conversationId);
  @override
  Future<void> clearAllConversations() async {
    _convs.clear();
    _msgs.clear();
  }

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async =>
      _msgs.where((m) => m.conversationId == conversationId).toList();
  @override
  Future<void> saveMessage(ChatMessage message) async => _msgs.add(message);
}

class _FakeMicClient implements MicrophoneServiceClient {
  @override
  Stream<MicrophoneStateSnapshot> get stateStream => const Stream.empty();
  @override
  Future<MicrophoneStateSnapshot> getStatus() async =>
      const MicrophoneStateSnapshot();
  @override
  Future<MicrophonePermissionResult> requestPermissions() async =>
      const MicrophonePermissionResult(
        microphoneGranted: true,
        notificationGranted: true,
        microphonePermanentlyDenied: false,
        snapshot: MicrophoneStateSnapshot(
          microphonePermissionGranted: true,
          notificationPermissionGranted: true,
        ),
      );
  @override
  Future<MicrophoneStateSnapshot> startListening() async =>
      const MicrophoneStateSnapshot(
        status: MicrophoneServiceStatus.listening,
        isServiceRunning: true,
        microphonePermissionGranted: true,
      );
  @override
  Future<MicrophoneStateSnapshot> pauseListening() async =>
      const MicrophoneStateSnapshot(
        status: MicrophoneServiceStatus.paused,
        isServiceRunning: true,
        microphonePermissionGranted: true,
      );
  @override
  Future<MicrophoneStateSnapshot> resumeListening() async =>
      const MicrophoneStateSnapshot(
        status: MicrophoneServiceStatus.listening,
        isServiceRunning: true,
        microphonePermissionGranted: true,
      );
  @override
  Future<MicrophoneStateSnapshot> stopListening() async =>
      const MicrophoneStateSnapshot(status: MicrophoneServiceStatus.stopped);
  @override
  Future<bool> openAppSettings() async => true;
}

void main() {
  testWidgets('renders Phase 1 + Phase 2A home screen cleanly', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final assistantProvider = AssistantProvider(
      aiService: _FakeLocalAIService(),
      memoryService: _InMemoryMemoryService(),
      settingsService: SettingsService(),
      deviceInfoChannel: DeviceInfoChannel(),
    );
    final microphoneProvider = MicrophoneProvider(client: _FakeMicClient());

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AssistantProvider>.value(
            value: assistantProvider,
          ),
          ChangeNotifierProvider<MicrophoneProvider>.value(
            value: microphoneProvider,
          ),
        ],
        child: const PersonalAiApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Personal AI'), findsWidgets);
    expect(find.text('Local Model Required'), findsOneWidget);
    expect(find.text('Mic Service • Stopped'), findsOneWidget);
    expect(find.byIcon(Icons.tune_rounded), findsOneWidget);
  });
}
