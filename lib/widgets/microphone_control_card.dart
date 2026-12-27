import 'package:material_ui/material_ui.dart';

import '../models/microphone_models.dart';
import '../theme/app_theme.dart';

class MicrophoneControlCard extends StatelessWidget {
  final MicrophoneStateSnapshot snapshot;
  final String? notice;
  final bool isBusy;
  final bool microphonePermanentlyDenied;
  final VoidCallback onStart;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onStop;
  final VoidCallback onOpenSettings;

  const MicrophoneControlCard({
    super.key,
    required this.snapshot,
    required this.notice,
    required this.isBusy,
    required this.microphonePermanentlyDenied,
    required this.onStart,
    required this.onPause,
    required this.onResume,
    required this.onStop,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final (Color accent, IconData icon, String subtitle) =
        switch (snapshot.status) {
      MicrophoneServiceStatus.listening => (
          AppColors.success,
          Icons.mic_rounded,
          'Foreground service active • local 16 kHz PCM (not saved or sent)',
        ),
      MicrophoneServiceStatus.starting => (
          AppColors.cyan,
          Icons.mic_none_rounded,
          'Starting Android foreground microphone service…',
        ),
      MicrophoneServiceStatus.paused => (
          AppColors.warning,
          Icons.pause_circle_outline_rounded,
          'Microphone released while paused • notification ready',
        ),
      MicrophoneServiceStatus.interrupted => (
          AppColors.warning,
          Icons.phone_in_talk_outlined,
          snapshot.errorMessage ?? 'Microphone interrupted by another app.',
        ),
      MicrophoneServiceStatus.error => (
          AppColors.danger,
          Icons.error_outline_rounded,
          snapshot.errorMessage ?? 'Microphone service encountered an error.',
        ),
      MicrophoneServiceStatus.stopped => (
          AppColors.textMuted,
          Icons.mic_off_outlined,
          'Phase 2A mic service stopped • tap Start to test local capture',
        ),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: snapshot.status == MicrophoneServiceStatus.listening
                ? AppColors.success.withValues(alpha: 0.45)
                : snapshot.status == MicrophoneServiceStatus.error
                    ? AppColors.danger.withValues(alpha: 0.45)
                    : AppColors.surfaceBorder,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: accent),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Mic Service • ${snapshot.status.label}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _buildActions(),
              ],
            ),
            if (snapshot.isListening) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: snapshot.audioLevel.clamp(0.02, 1.0),
                        minHeight: 4,
                        color: AppColors.cyan,
                        backgroundColor: AppColors.surfaceBorder,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${(snapshot.framesCaptured / 1000).toStringAsFixed(0)}k smp',
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppColors.textMuted,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
            if (notice != null && notice!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(
                    Icons.notifications_off_outlined,
                    size: 13,
                    color: AppColors.warning,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      notice!,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.warning,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (microphonePermanentlyDenied ||
                snapshot.errorCode == 'permission_permanently_denied') ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: AppColors.cyan,
                  ),
                  onPressed: onOpenSettings,
                  icon: const Icon(Icons.settings_outlined, size: 15),
                  label: const Text(
                    'Open App Info',
                    style: TextStyle(fontSize: 11.5),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildActions() {
    if (isBusy) {
      return const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }

    return switch (snapshot.status) {
      MicrophoneServiceStatus.listening ||
      MicrophoneServiceStatus.starting =>
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _MiniActionButton(
              icon: Icons.pause_rounded,
              tooltip: 'Pause microphone',
              color: AppColors.warning,
              onPressed: onPause,
            ),
            const SizedBox(width: 4),
            _MiniActionButton(
              icon: Icons.stop_rounded,
              tooltip: 'Stop microphone service',
              color: AppColors.danger,
              onPressed: onStop,
            ),
          ],
        ),
      MicrophoneServiceStatus.paused ||
      MicrophoneServiceStatus.interrupted =>
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _MiniActionButton(
              icon: Icons.play_arrow_rounded,
              tooltip: 'Resume microphone',
              color: AppColors.success,
              onPressed: onResume,
            ),
            const SizedBox(width: 4),
            _MiniActionButton(
              icon: Icons.stop_rounded,
              tooltip: 'Stop microphone service',
              color: AppColors.danger,
              onPressed: onStop,
            ),
          ],
        ),
      MicrophoneServiceStatus.stopped ||
      MicrophoneServiceStatus.error =>
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            backgroundColor: AppColors.cyan.withValues(alpha: 0.14),
            foregroundColor: AppColors.cyan,
          ),
          onPressed: onStart,
          icon: const Icon(Icons.mic_rounded, size: 15),
          label: Text(
            snapshot.status == MicrophoneServiceStatus.error ? 'Retry' : 'Start',
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
        ),
    };
  }
}

class _MiniActionButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onPressed;

  const _MiniActionButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      style: IconButton.styleFrom(
        backgroundColor: color.withValues(alpha: 0.14),
        foregroundColor: color,
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
    );
  }
}
