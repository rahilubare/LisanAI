import 'package:shared_preferences/shared_preferences.dart';

class AssistantSettings {
  final String displayName;
  final String wakeWord;
  final String selectedModelId;
  final int idleUnloadMinutes;
  final String systemPrompt;
  final int maxTokens;

  /// Hard-locked false per strict local-first policy.
  final bool telemetryEnabled;

  const AssistantSettings({
    required this.displayName,
    required this.wakeWord,
    required this.selectedModelId,
    required this.idleUnloadMinutes,
    required this.systemPrompt,
    required this.maxTokens,
    this.telemetryEnabled = false,
  });

  static const String defaultDisplayName = 'Personal AI';
  static const String defaultWakeWord = 'Hey Assistant';
  static const String defaultModelId = 'qwen3-0.6b-q4_k_m';
  static const int defaultIdleUnloadMinutes = 5;
  static const int defaultMaxTokens = 384;
  static const String defaultSystemPrompt =
      'You are a private, on-device Android personal assistant. '
      'Everything runs locally on the user phone with no cloud AI. '
      'Be concise, helpful, clear, and honest about what you cannot do.';

  AssistantSettings copyWith({
    String? displayName,
    String? wakeWord,
    String? selectedModelId,
    int? idleUnloadMinutes,
    String? systemPrompt,
    int? maxTokens,
  }) {
    return AssistantSettings(
      displayName: displayName ?? this.displayName,
      wakeWord: wakeWord ?? this.wakeWord,
      selectedModelId: selectedModelId ?? this.selectedModelId,
      idleUnloadMinutes: idleUnloadMinutes ?? this.idleUnloadMinutes,
      systemPrompt: systemPrompt ?? this.systemPrompt,
      maxTokens: maxTokens ?? this.maxTokens,
      telemetryEnabled: false,
    );
  }
}

class SettingsService {
  static const _kDisplayName = 'assistant_display_name';
  static const _kWakeWord = 'assistant_wake_word';
  static const _kSelectedModelId = 'selected_model_id';
  static const _kIdleUnloadMinutes = 'idle_unload_minutes';
  static const _kSystemPrompt = 'system_prompt';
  static const _kMaxTokens = 'max_tokens';

  SharedPreferences? _prefs;

  Future<SharedPreferences> get _instance async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  Future<AssistantSettings> load() async {
    final prefs = await _instance;
    final displayName = prefs.getString(_kDisplayName)?.trim();
    final wakeWord = prefs.getString(_kWakeWord)?.trim();
    final systemPrompt = prefs.getString(_kSystemPrompt)?.trim();
    return AssistantSettings(
      displayName: (displayName == null || displayName.isEmpty)
          ? AssistantSettings.defaultDisplayName
          : displayName,
      wakeWord: (wakeWord == null || wakeWord.isEmpty)
          ? AssistantSettings.defaultWakeWord
          : wakeWord,
      selectedModelId: prefs.getString(_kSelectedModelId) ??
          AssistantSettings.defaultModelId,
      idleUnloadMinutes: prefs.getInt(_kIdleUnloadMinutes) ??
          AssistantSettings.defaultIdleUnloadMinutes,
      systemPrompt: (systemPrompt == null || systemPrompt.isEmpty)
          ? AssistantSettings.defaultSystemPrompt
          : systemPrompt,
      maxTokens: prefs.getInt(_kMaxTokens) ?? AssistantSettings.defaultMaxTokens,
      telemetryEnabled: false,
    );
  }

  Future<void> save(AssistantSettings settings) async {
    final prefs = await _instance;
    await prefs.setString(_kDisplayName, settings.displayName.trim());
    await prefs.setString(_kWakeWord, settings.wakeWord.trim());
    await prefs.setString(_kSelectedModelId, settings.selectedModelId);
    await prefs.setInt(_kIdleUnloadMinutes, settings.idleUnloadMinutes);
    await prefs.setString(_kSystemPrompt, settings.systemPrompt.trim());
    await prefs.setInt(_kMaxTokens, settings.maxTokens);
  }
}
