import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/assistant_provider.dart';
import '../providers/microphone_provider.dart';
import '../theme/app_theme.dart';
import 'models_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _nameController;
  late TextEditingController _wakeWordController;
  late TextEditingController _systemPromptController;
  final TextEditingController _memoryKeyController = TextEditingController();
  final TextEditingController _memoryValueController = TextEditingController();
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    final settings = context.read<AssistantProvider>().settings;
    _nameController = TextEditingController(text: settings.displayName);
    _wakeWordController = TextEditingController(text: settings.wakeWord);
    _systemPromptController =
        TextEditingController(text: settings.systemPrompt);
    _initialized = true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _wakeWordController.dispose();
    _systemPromptController.dispose();
    _memoryKeyController.dispose();
    _memoryValueController.dispose();
    super.dispose();
  }

  Future<void> _saveIdentity(AssistantProvider provider) async {
    final name = _nameController.text.trim();
    final wake = _wakeWordController.text.trim();
    final prompt = _systemPromptController.text.trim();
    await provider.updateSettings(
      provider.settings.copyWith(
        displayName: name.isEmpty ? 'Personal AI' : name,
        wakeWord: wake.isEmpty ? 'Hey Assistant' : wake,
        systemPrompt: prompt.isEmpty
            ? provider.settings.systemPrompt
            : prompt,
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Saved locally.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AssistantProvider>();
    final settings = provider.settings;
    final profile = provider.deviceProfile;
    final cactus = provider.cactusStatus;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings & Privacy'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _SectionLabel('ASSISTANT IDENTITY'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: 'Assistant Display Name',
                      hintText: 'Personal AI',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _wakeWordController,
                    decoration: const InputDecoration(
                      labelText: 'Wake-Word Phrase (Phase 2)',
                      hintText: 'Hey Assistant',
                      helperText:
                          'Configured now for Phase 2 offline Sherpa-ONNX keyword spotting.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _systemPromptController,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Local System Prompt',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed: () => _saveIdentity(provider),
                      icon: const Icon(Icons.save_outlined, size: 18),
                      label: const Text('Save Identity'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          _SectionLabel('LOCAL AI MODEL & RAM'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.memory_rounded,
                    color: AppColors.cyan,
                  ),
                  title: const Text('Manage Local Models'),
                  subtitle: Text(
                    provider.isModelReady
                        ? 'Loaded: ${provider.selectedModelSpec.name}'
                        : 'Selected: ${provider.selectedModelSpec.name} (not loaded)',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const ModelsScreen()),
                  ),
                ),
                const Divider(),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Auto-unload model when idle',
                          style: TextStyle(fontSize: 13.5),
                        ),
                      ),
                      DropdownButton<int>(
                        value: settings.idleUnloadMinutes,
                        dropdownColor: AppColors.surfaceElevated,
                        underline: const SizedBox.shrink(),
                        items: const [
                          DropdownMenuItem(value: 0, child: Text('Never')),
                          DropdownMenuItem(value: 2, child: Text('2 min')),
                          DropdownMenuItem(value: 5, child: Text('5 min')),
                          DropdownMenuItem(value: 10, child: Text('10 min')),
                          DropdownMenuItem(value: 15, child: Text('15 min')),
                        ],
                        onChanged: (val) {
                          if (val == null) return;
                          provider.updateSettings(
                            settings.copyWith(idleUnloadMinutes: val),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const Divider(),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Max reply tokens',
                          style: TextStyle(fontSize: 13.5),
                        ),
                      ),
                      DropdownButton<int>(
                        value: settings.maxTokens,
                        dropdownColor: AppColors.surfaceElevated,
                        underline: const SizedBox.shrink(),
                        items: const [
                          DropdownMenuItem(value: 192, child: Text('192')),
                          DropdownMenuItem(value: 384, child: Text('384')),
                          DropdownMenuItem(value: 512, child: Text('512')),
                          DropdownMenuItem(value: 1024, child: Text('1024')),
                        ],
                        onChanged: (val) {
                          if (val == null) return;
                          provider.updateSettings(
                            settings.copyWith(maxTokens: val),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _SectionLabel('LOCAL MEMORY PREFERENCES'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Saved locally in SQLite and injected into the on-device system prompt.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _memoryKeyController,
                          decoration: const InputDecoration(
                            hintText: 'Key (e.g. tone)',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _memoryValueController,
                          decoration: const InputDecoration(
                            hintText: 'Value (e.g. brief)',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton.filled(
                        onPressed: () async {
                          await provider.saveMemoryItem(
                            _memoryKeyController.text,
                            _memoryValueController.text,
                          );
                          _memoryKeyController.clear();
                          _memoryValueController.clear();
                        },
                        icon: const Icon(Icons.add_rounded, size: 20),
                      ),
                    ],
                  ),
                  if (provider.memories.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const Divider(),
                    for (final entry in provider.memories)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          entry.key,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          entry.value,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        trailing: IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: AppColors.textMuted,
                          ),
                          onPressed: () => provider.deleteMemoryItem(entry.id),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          _SectionLabel('HYPEROS / POCO X7 PRO BATTERY GUIDANCE'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    profile?.isXiaomiOrPoco == true
                        ? 'Xiaomi / POCO device detected (${profile!.model}). '
                            'HyperOS aggressively suspends background services.'
                        : 'For reliable background wake-word operation in Phase 2, '
                            'configure Android battery restrictions.',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '• Set Battery Saver to "No restrictions" for this app.\n'
                    '• Enable Autostart when Phase 2 wake-word service is added.\n'
                    '• Note: Android & HyperOS do not guarantee uninterrupted '
                    'always-on microphone listening on the lock screen.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: provider.openBatteryOptimizationSettings,
                        icon: const Icon(Icons.battery_saver_rounded, size: 17),
                        label: const Text('Battery Settings'),
                      ),
                      OutlinedButton.icon(
                        onPressed: provider.openAppSettings,
                        icon: const Icon(Icons.app_settings_alt_rounded, size: 17),
                        label: const Text('App Info'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          _SectionLabel('ENGINE & PRIVACY AUDIT'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _AuditRow(
                    label: 'Active Engine',
                    value: provider.engineName,
                  ),
                  const SizedBox(height: 6),
                  _AuditRow(
                    label: 'Cloud LLM Fallback',
                    value: 'DISABLED (never sends prompts externally)',
                    valueColor: AppColors.success,
                  ),
                  const SizedBox(height: 6),
                  _AuditRow(
                    label: 'Telemetry',
                    value: 'OFF (hard-locked)',
                    valueColor: AppColors.success,
                  ),
                  const SizedBox(height: 6),
                  _AuditRow(
                    label: 'API Keys Required',
                    value: 'None (no OpenAI / Gemini / Anthropic)',
                    valueColor: AppColors.success,
                  ),
                  const SizedBox(height: 6),
                  _AuditRow(
                    label: 'Android Cloud Backup',
                    value: 'Disabled (allowBackup=false)',
                    valueColor: AppColors.success,
                  ),
                  const Divider(height: 18),
                  const Text(
                    'Cactus SDK Audit Note',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.warning,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    cactus['reason'] ??
                        'cactus-flutter and cactus-kotlin were archived on Jul 24, 2026; '
                            'cactus-android:1.4.3-beta cannot load current HF weights (#795).',
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.4,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          _SectionLabel('PERMISSIONS STATUS (PHASE 2A)'),
          Card(
            child: Column(
              children: [
                const ListTile(
                  dense: true,
                  leading: Icon(Icons.wifi_rounded, color: AppColors.cyan),
                  title: Text('INTERNET & ACCESS_NETWORK_STATE'),
                  subtitle: Text(
                    'Used solely for user-initiated local model downloads. '
                    'Offline afterward.',
                  ),
                ),
                const Divider(),
                _PermissionStatusTile(
                  icon: Icons.mic_rounded,
                  title: 'RECORD_AUDIO (Microphone)',
                  granted: context.watch<MicrophoneProvider>().microphoneGranted,
                  subtitle:
                      'Runtime permission for Phase 2A local AudioRecord capture. '
                      'Audio is never saved or transmitted.',
                ),
                const Divider(),
                _PermissionStatusTile(
                  icon: Icons.notifications_active_outlined,
                  title: 'POST_NOTIFICATIONS (Android 13+)',
                  granted:
                      context.watch<MicrophoneProvider>().notificationGranted,
                  subtitle:
                      'Shows persistent foreground notification with Start, Pause, and Stop controls.',
                ),
                const Divider(),
                const ListTile(
                  dense: true,
                  leading: Icon(Icons.layers_outlined, color: AppColors.cyan),
                  title: Text('FOREGROUND_SERVICE_MICROPHONE'),
                  subtitle: Text(
                    'Required on Android 14+ to keep explicit user-started microphone capture active when minimized or locked. '
                    'No boot auto-start receiver is registered.',
                  ),
                ),
                const Divider(),
                const ListTile(
                  dense: true,
                  leading: Icon(
                    Icons.block_rounded,
                    color: AppColors.textMuted,
                  ),
                  title: Text('Contacts, Notifications Access, Calls, Gmail'),
                  subtitle: Text(
                    'NOT requested in Phase 2A (minimal-permission policy). '
                    'Deferred to Phases 3–4.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _SectionLabel('DATA MANAGEMENT'),
          Card(
            child: ListTile(
              leading: const Icon(
                Icons.delete_forever_outlined,
                color: AppColors.danger,
              ),
              title: const Text(
                'Delete All Local Conversation History',
                style: TextStyle(color: AppColors.danger),
              ),
              subtitle: Text(
                '${provider.conversations.length} conversation(s) stored in SQLite.',
              ),
              onTap: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Delete all history?'),
                    content: const Text(
                      'This permanently erases all local chats from this device.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.danger,
                        ),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Delete'),
                      ),
                    ],
                  ),
                );
                if (confirmed == true) {
                  await provider.clearAllConversations();
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;

  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
          color: AppColors.textMuted,
        ),
      ),
    );
  }
}

class _AuditRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _AuditRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 132,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textMuted,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

class _PermissionStatusTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool granted;

  const _PermissionStatusTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.granted,
  });

  @override
  Widget build(BuildContext context) {
    final badgeColor = granted ? AppColors.success : AppColors.warning;
    return ListTile(
      dense: true,
      leading: Icon(icon, color: granted ? AppColors.cyan : AppColors.warning),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: badgeColor.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: badgeColor.withValues(alpha: 0.45)),
        ),
        child: Text(
          granted ? 'Granted' : 'Denied',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: badgeColor,
          ),
        ),
      ),
    );
  }
}

