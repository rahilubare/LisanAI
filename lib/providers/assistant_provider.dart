import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../models/assistant_models.dart';
import '../models/conversation_models.dart';
import '../services/device_info_channel.dart';
import '../services/local_ai_service.dart';
import '../services/memory_service.dart';
import '../services/settings_service.dart';

class AssistantProvider extends ChangeNotifier {
  AssistantProvider({
    required this._aiService,
    required this._memoryService,
    required this._settingsService,
    required this._deviceInfoChannel,
  });

  final LocalAIService _aiService;
  final MemoryService _memoryService;
  final SettingsService _settingsService;
  final DeviceInfoChannel _deviceInfoChannel;
  final Uuid _uuid = const Uuid();

  AssistantSettings _settings = const AssistantSettings(
    displayName: AssistantSettings.defaultDisplayName,
    wakeWord: AssistantSettings.defaultWakeWord,
    selectedModelId: AssistantSettings.defaultModelId,
    idleUnloadMinutes: AssistantSettings.defaultIdleUnloadMinutes,
    systemPrompt: AssistantSettings.defaultSystemPrompt,
    maxTokens: AssistantSettings.defaultMaxTokens,
  );
  DeviceProfile? _deviceProfile;
  Map<String, String> _cactusStatus = const {};

  final Map<String, ModelInstallStatus> _modelStatuses = {};
  final Map<String, ModelDownloadProgress> _downloadProgress = {};

  List<Conversation> _conversations = [];
  Conversation? _activeConversation;
  List<ChatMessage> _messages = [];
  List<MemoryEntry> _memories = [];

  AssistantOrbState _orbState = AssistantOrbState.idle;
  String? _statusMessage;
  String? _lastError;
  String _modelsDirPath = '';
  bool _initialized = false;
  bool _isGenerating = false;
  bool _isDownloading = false;

  Timer? _idleUnloadTimer;
  StreamSubscription<GenerationChunk>? _generationSub;
  StreamSubscription<ModelDownloadProgress>? _downloadSub;

  // Getters
  AssistantSettings get settings => _settings;
  DeviceProfile? get deviceProfile => _deviceProfile;
  Map<String, String> get cactusStatus => _cactusStatus;
  String get engineName => _aiService.engineName;
  String get engineVersionNote => _aiService.engineVersionNote;
  String? get loadedModelId => _aiService.loadedModelId;
  bool get isModelReady => _aiService.isModelReady();
  bool get isInitialized => _initialized;
  bool get isGenerating => _isGenerating;
  bool get isDownloading => _isDownloading;
  bool get isOnline => _deviceProfile?.isOnline ?? false;
  String get modelsDirPath => _modelsDirPath;

  AssistantOrbState get orbState => _orbState;
  String? get statusMessage => _statusMessage;
  String? get lastError => _lastError;

  List<Conversation> get conversations => List.unmodifiable(_conversations);
  Conversation? get activeConversation => _activeConversation;
  List<ChatMessage> get messages => List.unmodifiable(_messages);
  List<MemoryEntry> get memories => List.unmodifiable(_memories);

  LocalModelSpec get selectedModelSpec =>
      LocalModelCatalog.byId(_settings.selectedModelId);

  ModelInstallStatus statusForModel(String modelId) =>
      _modelStatuses[modelId] ?? ModelInstallStatus.notDownloaded;

  ModelDownloadProgress? downloadProgressFor(String modelId) =>
      _downloadProgress[modelId];

  Future<void> bootstrap() async {
    if (_initialized) return;

    _deviceInfoChannel.setMemoryPressureHandler(_handleMemoryPressure);
    _settings = await _settingsService.load();
    _deviceProfile = await _deviceInfoChannel.getDeviceProfile();
    _cactusStatus = await _deviceInfoChannel.getCactusBridgeStatus();
    _modelsDirPath = await _aiService.getModelsDirectoryPath();

    await refreshModelStatuses();
    await _loadConversations();
    _memories = await _memoryService.retrieveMemory();

    _initialized = true;
    notifyListeners();

    // Auto-load the selected model if it is already verified on disk and RAM allows.
    final selectedStatus = statusForModel(_settings.selectedModelId);
    final profile = _deviceProfile;
    if (selectedStatus == ModelInstallStatus.downloaded &&
        (profile == null || !profile.lowMemory)) {
      await loadModel(_settings.selectedModelId, silentIfLowMem: true);
    }
  }

  Future<void> refreshDeviceProfile() async {
    _deviceProfile = await _deviceInfoChannel.getDeviceProfile();
    notifyListeners();
  }

  Future<void> refreshModelStatuses() async {
    for (final spec in LocalModelCatalog.models) {
      _modelStatuses[spec.id] = await _aiService.getModelStatus(spec.id);
    }
    notifyListeners();
  }

  Future<void> _loadConversations() async {
    _conversations = await _memoryService.listConversations();
    if (_conversations.isNotEmpty) {
      final currentId = _activeConversation?.id;
      final match = _conversations.where((c) => c.id == currentId).firstOrNull;
      _activeConversation = match ?? _conversations.first;
      _messages = await _memoryService.loadMessages(_activeConversation!.id);
    } else {
      _activeConversation = null;
      _messages = [];
    }
    notifyListeners();
  }

  Future<void> startNewConversation() async {
    if (_isGenerating) {
      cancelGeneration();
    }
    _activeConversation = null;
    _messages = [];
    _lastError = null;
    _statusMessage = null;
    if (_orbState == AssistantOrbState.error) {
      _orbState = AssistantOrbState.idle;
    }
    notifyListeners();
  }

  Future<void> selectConversation(Conversation conversation) async {
    if (_isGenerating) {
      cancelGeneration();
    }
    _activeConversation = conversation;
    _messages = await _memoryService.loadMessages(conversation.id);
    _lastError = null;
    notifyListeners();
  }

  Future<void> deleteConversation(String conversationId) async {
    await _memoryService.deleteConversation(conversationId);
    if (_activeConversation?.id == conversationId) {
      _activeConversation = null;
      _messages = [];
    }
    await _loadConversations();
  }

  Future<void> clearAllConversations() async {
    if (_isGenerating) {
      cancelGeneration();
    }
    await _memoryService.clearAllConversations();
    _conversations = [];
    _activeConversation = null;
    _messages = [];
    _statusMessage = 'All local conversation history deleted.';
    notifyListeners();
  }

  Future<void> updateSettings(AssistantSettings updated) async {
    _settings = updated;
    await _settingsService.save(updated);
    _resetIdleUnloadTimer();
    notifyListeners();
  }

  Future<void> saveMemoryItem(String key, String value) async {
    if (key.trim().isEmpty || value.trim().isEmpty) return;
    await _memoryService.saveMemory(key: key, value: value);
    _memories = await _memoryService.retrieveMemory();
    notifyListeners();
  }

  Future<void> deleteMemoryItem(String id) async {
    await _memoryService.deleteMemory(id);
    _memories = await _memoryService.retrieveMemory();
    notifyListeners();
  }

  Future<void> downloadModel(String modelId) async {
    if (_isDownloading) return;
    await refreshDeviceProfile();

    _isDownloading = true;
    _lastError = null;
    _modelStatuses[modelId] = ModelInstallStatus.downloading;
    _statusMessage = 'Downloading ${LocalModelCatalog.byId(modelId).name}...';
    notifyListeners();

    final completer = Completer<void>();
    _downloadSub?.cancel();
    _downloadSub = _aiService
        .downloadModel(
          modelId,
          freeStorageBytes: _deviceProfile?.freeStorageBytes,
        )
        .listen(
      (progress) {
        _downloadProgress[modelId] = progress;
        _modelStatuses[modelId] = progress.status;
        if (progress.status == ModelInstallStatus.verifying) {
          _statusMessage = 'Verifying SHA-256 checksum...';
        } else if (progress.status == ModelInstallStatus.downloaded) {
          _statusMessage =
              'Verified ${LocalModelCatalog.byId(modelId).name}. Ready offline.';
          _lastError = null;
        } else if (progress.errorMessage != null) {
          _lastError = progress.errorMessage;
          _statusMessage = progress.errorMessage;
        }
        notifyListeners();
      },
      onError: (Object error) {
        _lastError = '$error';
        _modelStatuses[modelId] = ModelInstallStatus.error;
        _isDownloading = false;
        notifyListeners();
        if (!completer.isCompleted) completer.complete();
      },
      onDone: () {
        _isDownloading = false;
        notifyListeners();
        if (!completer.isCompleted) completer.complete();
      },
    );

    await completer.future;
    await refreshDeviceProfile();
    if (statusForModel(modelId) == ModelInstallStatus.downloaded &&
        _settings.selectedModelId == modelId &&
        !isModelReady) {
      await loadModel(modelId);
    }
  }

  void cancelDownload() {
    _aiService.cancelDownload();
    _isDownloading = false;
    notifyListeners();
  }

  Future<bool> verifyModel(String modelId) async {
    _statusMessage = 'Checking SHA-256 integrity...';
    notifyListeners();
    final ok = await _aiService.verifyModelIntegrity(modelId);
    _modelStatuses[modelId] =
        ok ? ModelInstallStatus.downloaded : ModelInstallStatus.corrupted;
    _statusMessage = ok
        ? 'Integrity verified (exact SHA-256 match).'
        : 'Verification failed. Re-download required.';
    notifyListeners();
    return ok;
  }

  Future<void> deleteModel(String modelId) async {
    if (_aiService.loadedModelId == modelId) {
      await unloadModel();
    }
    await _aiService.deleteModel(modelId);
    _downloadProgress.remove(modelId);
    _modelStatuses[modelId] = ModelInstallStatus.notDownloaded;
    _statusMessage = 'Deleted ${LocalModelCatalog.byId(modelId).name}.';
    await refreshDeviceProfile();
    notifyListeners();
  }

  Future<void> loadModel(
    String modelId, {
    bool silentIfLowMem = false,
  }) async {
    final spec = LocalModelCatalog.byId(modelId);
    await refreshDeviceProfile();

    if (silentIfLowMem && (_deviceProfile?.lowMemory ?? false)) {
      _statusMessage =
          'Skipped auto-load due to low available RAM. Tap Load when ready.';
      notifyListeners();
      return;
    }

    _orbState = AssistantOrbState.loadingModel;
    _lastError = null;
    _statusMessage = 'Loading ${spec.name} into memory...';
    notifyListeners();

    try {
      final ctx = _deviceProfile?.recommendedContextSize(spec) ??
          spec.defaultContextSize;
      final threads = _deviceProfile?.recommendedThreads ?? 4;
      await _aiService.initialize(
        modelId: spec.id,
        contextSize: ctx,
        threads: threads,
      );
      if (_settings.selectedModelId != spec.id) {
        await updateSettings(_settings.copyWith(selectedModelId: spec.id));
      }
      _orbState = AssistantOrbState.idle;
      _statusMessage = '${spec.name} ready offline (ctx $ctx, $threads threads).';
      _resetIdleUnloadTimer();
    } catch (e) {
      _orbState = AssistantOrbState.error;
      _lastError = '$e';
      _statusMessage = 'Failed to load model.';
    }
    notifyListeners();
  }

  Future<void> unloadModel({String? reason}) async {
    _idleUnloadTimer?.cancel();
    await _aiService.unloadModel();
    if (_orbState != AssistantOrbState.error) {
      _orbState = AssistantOrbState.idle;
    }
    _statusMessage = reason ?? 'Model unloaded to free RAM.';
    notifyListeners();
  }

  Future<void> sendMessage(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty || _isGenerating) return;

    if (!isModelReady) {
      _lastError =
          'No local model is loaded yet. Download and load a model in Models.';
      _orbState = AssistantOrbState.error;
      notifyListeners();
      return;
    }

    _lastError = null;
    _idleUnloadTimer?.cancel();

    // Create conversation lazily on first message.
    if (_activeConversation == null) {
      final now = DateTime.now();
      final title = text.length > 42 ? '${text.substring(0, 42)}…' : text;
      final conv = Conversation(
        id: _uuid.v4(),
        title: title,
        createdAt: now,
        updatedAt: now,
        modelId: loadedModelId,
      );
      _activeConversation = conv;
      await _memoryService.storeConversation(conv);
      _conversations = [conv, ..._conversations];
    }

    final conversationId = _activeConversation!.id;
    final userMsg = ChatMessage(
      id: _uuid.v4(),
      conversationId: conversationId,
      role: MessageRole.user,
      content: text,
      createdAt: DateTime.now(),
    );
    await _memoryService.saveMessage(userMsg);
    _messages = [..._messages, userMsg];

    final assistantId = _uuid.v4();
    final assistantPlaceholder = ChatMessage(
      id: assistantId,
      conversationId: conversationId,
      role: MessageRole.assistant,
      content: '',
      createdAt: DateTime.now(),
      isStreaming: true,
    );
    _messages = [..._messages, assistantPlaceholder];

    _isGenerating = true;
    _orbState = AssistantOrbState.thinking;
    _statusMessage = 'Thinking locally on device...';
    notifyListeners();

    // Keep recent context window compact for mobile RAM and latency.
    final contextHistory = _messages
        .where((m) => m.id != assistantId && !m.isError)
        .toList();
    final trimmedHistory = contextHistory.length > 16
        ? contextHistory.sublist(contextHistory.length - 16)
        : contextHistory;

    final buffer = StringBuffer();
    InferenceMetrics? finalMetrics;
    bool hadError = false;

    final systemPromptWithMemory = _buildSystemPrompt();

    try {
      final completer = Completer<void>();
      _generationSub?.cancel();
      _generationSub = _aiService
          .generateResponseStream(
            messages: trimmedHistory,
            systemPrompt: systemPromptWithMemory,
            maxTokens: _settings.maxTokens,
          )
          .listen(
        (chunk) {
          if (chunk.token.isNotEmpty) {
            buffer.write(chunk.token);
            _replaceMessage(
              assistantId,
              assistantPlaceholder.copyWith(
                content: buffer.toString(),
                isStreaming: true,
              ),
            );
            notifyListeners();
          }
          if (chunk.done) {
            finalMetrics = chunk.metrics;
          }
        },
        onError: (Object error) {
          hadError = true;
          _lastError = '$error';
          _replaceMessage(
            assistantId,
            assistantPlaceholder.copyWith(
              content: buffer.isEmpty
                  ? 'Local inference failed: $error'
                  : '${buffer.toString()}\n\n[Stopped: $error]',
              isError: true,
              isStreaming: false,
            ),
          );
          if (!completer.isCompleted) completer.complete();
        },
        onDone: () {
          if (!completer.isCompleted) completer.complete();
        },
      );

      await completer.future;
    } finally {
      _isGenerating = false;
      final finalContent = buffer.toString().trim();
      final finalMessage = hadError
          ? _messages.firstWhere((m) => m.id == assistantId)
          : assistantPlaceholder.copyWith(
              content: finalContent.isEmpty
                  ? '(Generation stopped.)'
                  : finalContent,
              tokensPerSecondX10: finalMetrics?.tokensPerSecond == null
                  ? null
                  : (finalMetrics!.tokensPerSecond! * 10).round(),
              ttftMs: finalMetrics?.timeToFirstTokenMs,
              totalTimeMs: finalMetrics?.totalTimeMs,
              isStreaming: false,
            );
      _replaceMessage(assistantId, finalMessage);
      await _memoryService.saveMessage(finalMessage);
      _orbState =
          hadError ? AssistantOrbState.error : AssistantOrbState.idle;
      _statusMessage = hadError ? 'Inference error.' : null;
      _resetIdleUnloadTimer();
      notifyListeners();
    }
  }

  void cancelGeneration() {
    _aiService.cancelGeneration();
    _isGenerating = false;
    _orbState = AssistantOrbState.idle;
    _statusMessage = 'Stopped.';
    notifyListeners();
  }

  Future<bool> openBatteryOptimizationSettings() =>
      _deviceInfoChannel.openBatteryOptimizationSettings();

  Future<bool> openAppSettings() => _deviceInfoChannel.openAppSettings();

  String _buildSystemPrompt() {
    final base = _settings.systemPrompt.trim();
    final nameLine = 'Your display name is ${_settings.displayName}.';
    if (_memories.isEmpty) {
      return '$base\n$nameLine';
    }
    final memLines = _memories
        .take(10)
        .map((m) => '- ${m.key}: ${m.value}')
        .join('\n');
    return '$base\n$nameLine\nSaved user preferences:\n$memLines';
  }

  void _replaceMessage(String id, ChatMessage updated) {
    final index = _messages.indexWhere((m) => m.id == id);
    if (index == -1) return;
    final next = List<ChatMessage>.of(_messages);
    next[index] = updated;
    _messages = next;
  }

  void _resetIdleUnloadTimer() {
    _idleUnloadTimer?.cancel();
    final mins = _settings.idleUnloadMinutes;
    if (mins <= 0 || !isModelReady) return;
    _idleUnloadTimer = Timer(Duration(minutes: mins), () {
      if (!_isGenerating && isModelReady) {
        unloadModel(
          reason: 'Model auto-unloaded after $mins min idle to save RAM.',
        );
      }
    });
  }

  void _handleMemoryPressure(int level) {
    if (isModelReady && !_isGenerating) {
      unloadModel(
        reason: 'Low device memory detected (Android trim $level). '
            'Model unloaded safely.',
      );
    }
  }

  void onAppLifecyclePaused() {
    // Release idle memory proactively when OS may kill background processes.
    _resetIdleUnloadTimer();
  }

  @override
  void dispose() {
    _idleUnloadTimer?.cancel();
    _generationSub?.cancel();
    _downloadSub?.cancel();
    _aiService.unloadModel();
    super.dispose();
  }
}
