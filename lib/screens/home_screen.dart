import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/assistant_models.dart';
import '../models/microphone_models.dart';
import '../providers/assistant_provider.dart';
import '../providers/microphone_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/conversation_drawer.dart';
import '../widgets/message_bubble.dart';
import '../widgets/microphone_control_card.dart';
import '../widgets/model_status_banner.dart';
import '../widgets/voice_orb.dart';
import 'models_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _submit(AssistantProvider provider) async {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;
    _inputController.clear();
    await provider.sendMessage(text);
    _scrollToBottom();
  }

  void _openModels() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ModelsScreen()),
    );
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
  }

  Future<void> _confirmClearAll(AssistantProvider provider) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete all conversation history?'),
        content: const Text(
          'This permanently deletes all local chats from the SQLite database on this phone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete All'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await provider.clearAllConversations();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AssistantProvider>();
    final mic = context.watch<MicrophoneProvider>();
    final messages = provider.messages;
    if (provider.isGenerating) {
      _scrollToBottom();
    }

    final effectiveOrbState = switch ((provider.orbState, mic.status)) {
      (AssistantOrbState.idle, MicrophoneServiceStatus.listening) =>
        AssistantOrbState.listening,
      (AssistantOrbState.idle, MicrophoneServiceStatus.error) =>
        AssistantOrbState.error,
      (AssistantOrbState.idle, MicrophoneServiceStatus.starting) =>
        AssistantOrbState.loadingModel,
      _ => provider.orbState,
    };

    final statusLabel = switch (effectiveOrbState) {
      AssistantOrbState.loadingModel => provider.orbState ==
              AssistantOrbState.loadingModel
          ? 'Loading local model…'
          : 'Starting microphone service…',
      AssistantOrbState.thinking => 'Thinking locally…',
      AssistantOrbState.listening => 'Listening locally (no audio saved)…',
      AssistantOrbState.speaking => 'Speaking…',
      AssistantOrbState.error =>
        mic.status == MicrophoneServiceStatus.error
            ? (mic.errorMessage ?? 'Microphone error')
            : 'Action needed',
      AssistantOrbState.idle => switch (mic.status) {
          MicrophoneServiceStatus.paused => 'Mic paused — microphone released',
          MicrophoneServiceStatus.interrupted =>
            'Mic interrupted by another app',
          _ => provider.isModelReady
              ? 'Ready offline'
              : 'Waiting for local model',
        },
    };

    return Scaffold(
      drawer: ConversationDrawer(
        assistantName: provider.settings.displayName,
        conversations: provider.conversations,
        activeConversation: provider.activeConversation,
        onNewChat: provider.startNewConversation,
        onSelect: provider.selectConversation,
        onDelete: provider.deleteConversation,
        onClearAll: () => _confirmClearAll(provider),
      ),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              provider.settings.displayName,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 11,
                  color: provider.isModelReady
                      ? AppColors.success
                      : AppColors.cyan,
                ),
                const SizedBox(width: 4),
                Text(
                  provider.isModelReady ? 'Offline • On-Device' : 'Local-First',
                  style: TextStyle(
                    fontSize: 11,
                    color: provider.isModelReady
                        ? AppColors.success
                        : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'New chat',
            icon: const Icon(Icons.edit_square),
            onPressed: provider.startNewConversation,
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.tune_rounded),
            onPressed: _openSettings,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            ModelStatusBanner(
              selectedModel: provider.selectedModelSpec,
              status: provider.statusForModel(provider.selectedModelSpec.id),
              isLoaded: provider.isModelReady,
              isOnline: provider.isOnline,
              progress: provider
                  .downloadProgressFor(provider.selectedModelSpec.id),
              onManageModels: () {
                final id = provider.selectedModelSpec.id;
                final st = provider.statusForModel(id);
                if (!provider.isModelReady &&
                    st == ModelInstallStatus.downloaded) {
                  provider.loadModel(id);
                } else {
                  _openModels();
                }
              },
            ),
            MicrophoneControlCard(
              snapshot: mic.snapshot,
              notice: mic.notice,
              isBusy: mic.isBusy,
              microphonePermanentlyDenied: mic.microphonePermanentlyDenied,
              onStart: mic.startListening,
              onPause: mic.pauseListening,
              onResume: mic.resumeListening,
              onStop: mic.stopListening,
              onOpenSettings: mic.openAppSettings,
            ),
            if (provider.lastError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.danger.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    provider.lastError!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
            Expanded(
              child: messages.isEmpty
                  ? _EmptyHeroView(
                      assistantName: provider.settings.displayName,
                      wakeWord: provider.settings.wakeWord,
                      orbState: effectiveOrbState,
                      audioLevel: mic.audioLevel,
                      statusLabel: provider.statusMessage ?? statusLabel,
                      isModelReady: provider.isModelReady,
                      onOrbTap: () {
                        if (mic.isListening) {
                          mic.pauseListening();
                        } else if (mic.isPaused || mic.isInterrupted) {
                          mic.resumeListening();
                        } else {
                          mic.startListening();
                        }
                      },
                      onQuickPrompt: provider.isModelReady
                          ? (prompt) {
                              _inputController.text = prompt;
                              _submit(provider);
                            }
                          : null,
                      onOpenModels: _openModels,
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.only(top: 10, bottom: 16),
                      itemCount: messages.length,
                      itemBuilder: (context, index) => MessageBubble(
                        message: messages[index],
                        assistantName: provider.settings.displayName,
                      ),
                    ),
            ),
            if (messages.isNotEmpty && provider.statusMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  provider.statusMessage!,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            _InputBar(
              controller: _inputController,
              isGenerating: provider.isGenerating,
              isModelReady: provider.isModelReady,
              micStatus: mic.status,
              wakeWord: provider.settings.wakeWord,
              onSend: () => _submit(provider),
              onStop: provider.cancelGeneration,
              onMicTap: () {
                if (mic.isListening) {
                  mic.pauseListening();
                } else if (mic.isPaused || mic.isInterrupted) {
                  mic.resumeListening();
                } else {
                  mic.startListening();
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyHeroView extends StatelessWidget {
  final String assistantName;
  final String wakeWord;
  final AssistantOrbState orbState;
  final double audioLevel;
  final String statusLabel;
  final bool isModelReady;
  final VoidCallback onOrbTap;
  final ValueChanged<String>? onQuickPrompt;
  final VoidCallback onOpenModels;

  const _EmptyHeroView({
    required this.assistantName,
    required this.wakeWord,
    required this.orbState,
    required this.audioLevel,
    required this.statusLabel,
    required this.isModelReady,
    required this.onOrbTap,
    required this.onQuickPrompt,
    required this.onOpenModels,
  });

  static const _samplePrompts = [
    'Explain how local AI protects privacy in 3 bullets.',
    'Write a quick morning checklist for focus.',
    'Summarize the difference between RAM and storage.',
  ];

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            VoiceOrb(
              state: orbState,
              audioLevel: audioLevel,
              size: 184,
              onTap: onOrbTap,
            ),
            const SizedBox(height: 14),
            Text(
              assistantName,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              statusLabel,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.cyanSoft,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Phase 2A: foreground mic capture only • "$wakeWord" wake word in Phase 2B',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 22),
            if (!isModelReady)
              FilledButton.icon(
                onPressed: onOpenModels,
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text('Download & Load Local Model'),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final prompt in _samplePrompts)
                    ActionChip(
                      backgroundColor: AppColors.surfaceElevated,
                      side: const BorderSide(color: AppColors.surfaceBorder),
                      label: Text(
                        prompt,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      onPressed: onQuickPrompt == null
                          ? null
                          : () => onQuickPrompt!(prompt),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool isGenerating;
  final bool isModelReady;
  final MicrophoneServiceStatus micStatus;
  final String wakeWord;
  final VoidCallback onSend;
  final VoidCallback onStop;
  final VoidCallback onMicTap;

  const _InputBar({
    required this.controller,
    required this.isGenerating,
    required this.isModelReady,
    required this.micStatus,
    required this.wakeWord,
    required this.onSend,
    required this.onStop,
    required this.onMicTap,
  });

  @override
  Widget build(BuildContext context) {
    final (IconData micIcon, Color micFg, Color micBg, String micTip) =
        switch (micStatus) {
      MicrophoneServiceStatus.listening => (
          Icons.mic_rounded,
          AppColors.success,
          AppColors.success.withValues(alpha: 0.16),
          'Listening locally — tap to pause',
        ),
      MicrophoneServiceStatus.starting => (
          Icons.mic_none_rounded,
          AppColors.cyan,
          AppColors.cyan.withValues(alpha: 0.14),
          'Starting microphone service…',
        ),
      MicrophoneServiceStatus.paused => (
          Icons.pause_rounded,
          AppColors.warning,
          AppColors.warning.withValues(alpha: 0.16),
          'Paused — tap to resume microphone',
        ),
      MicrophoneServiceStatus.interrupted => (
          Icons.phone_in_talk_outlined,
          AppColors.warning,
          AppColors.warning.withValues(alpha: 0.16),
          'Interrupted — tap to resume microphone',
        ),
      MicrophoneServiceStatus.error => (
          Icons.mic_off_outlined,
          AppColors.danger,
          AppColors.danger.withValues(alpha: 0.16),
          'Microphone error — tap to retry',
        ),
      MicrophoneServiceStatus.stopped => (
          Icons.mic_none_rounded,
          AppColors.textSecondary,
          AppColors.surfaceElevated,
          'Start foreground microphone service (Phase 2A)',
        ),
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(
          top: BorderSide(color: AppColors.surfaceBorder, width: 1),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          IconButton.filledTonal(
            style: IconButton.styleFrom(
              backgroundColor: micBg,
              foregroundColor: micFg,
            ),
            tooltip: micTip,
            onPressed: onMicTap,
            icon: Icon(micIcon, size: 20),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) {
                if (!isGenerating) onSend();
              },
              decoration: InputDecoration(
                hintText: isModelReady
                    ? 'Message locally (100% offline)…'
                    : 'Download a model to chat offline…',
              ),
            ),
          ),
          const SizedBox(width: 8),
          isGenerating
              ? IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.danger,
                    foregroundColor: Colors.white,
                  ),
                  tooltip: 'Stop generation',
                  onPressed: onStop,
                  icon: const Icon(Icons.stop_rounded, size: 22),
                )
              : IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.cyan,
                    foregroundColor: const Color(0xFF04131A),
                  ),
                  tooltip: 'Send locally',
                  onPressed: onSend,
                  icon: const Icon(Icons.arrow_upward_rounded, size: 22),
                ),
        ],
      ),
    );
  }
}
