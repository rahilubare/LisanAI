import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/assistant_models.dart';
import '../providers/assistant_provider.dart';
import '../theme/app_theme.dart';

class ModelsScreen extends StatelessWidget {
  const ModelsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AssistantProvider>();
    final profile = provider.deviceProfile;
    final recommendedId = profile?.recommendedModelId ?? 'qwen3-0.6b-q4_k_m';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Local Models'),
        actions: [
          IconButton(
            tooltip: 'Refresh storage & RAM',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              provider.refreshDeviceProfile();
              provider.refreshModelStatuses();
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          if (profile != null) _DeviceMemoryCard(profile: profile),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.cyan.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.verified_user_outlined,
                  color: AppColors.cyan,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Verified Local-Only Downloads',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Internet is used ONLY when you tap Download. Every GGUF file '
                        'must match its pinned official HuggingFace byte size and '
                        'SHA-256 checksum before it can load offline. Zero telemetry.',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                          height: 1.35,
                        ),
                      ),
                      if (provider.modelsDirPath.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Path: ${provider.modelsDirPath}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'COMPATIBLE QUANTIZED MODELS',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          for (final spec in LocalModelCatalog.models) ...[
            _ModelCard(
              spec: spec,
              isRecommended: spec.id == recommendedId,
              isLoaded: provider.loadedModelId == spec.id,
              isSelected: provider.settings.selectedModelId == spec.id,
              status: provider.statusForModel(spec.id),
              progress: provider.downloadProgressFor(spec.id),
              isAnyDownloading: provider.isDownloading,
              isOnline: provider.isOnline,
              onDownload: () => provider.downloadModel(spec.id),
              onCancel: provider.cancelDownload,
              onLoad: () => provider.loadModel(spec.id),
              onUnload: () => provider.unloadModel(),
              onVerify: () async {
                final ok = await provider.verifyModel(spec.id);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok
                          ? '${spec.name}: SHA-256 verified.'
                          : '${spec.name}: Verification failed!',
                    ),
                  ),
                );
              },
              onDelete: () => _confirmDelete(context, provider, spec),
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 8),
          _BenchmarkPlanCard(),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    AssistantProvider provider,
    LocalModelSpec spec,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${spec.name}?'),
        content: Text(
          'This removes ${spec.formattedSize} from local storage. '
          'You will need internet access to download it again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await provider.deleteModel(spec.id);
    }
  }
}

class _DeviceMemoryCard extends StatelessWidget {
  final DeviceProfile profile;

  const _DeviceMemoryCard({required this.profile});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.phone_android_rounded,
                  size: 18,
                  color: AppColors.cyan,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${profile.manufacturer} ${profile.model}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (profile.isOnline
                            ? AppColors.success
                            : AppColors.warning)
                        .withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    profile.isOnline ? 'Online' : 'Offline',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: profile.isOnline
                          ? AppColors.success
                          : AppColors.warning,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _StatChip(
                  label: 'RAM',
                  value:
                      '${profile.availableRamGb.toStringAsFixed(1)} / ${profile.totalRamGb.toStringAsFixed(1)} GB free',
                ),
                _StatChip(
                  label: 'Storage',
                  value: '${profile.freeStorageGb.toStringAsFixed(1)} GB free',
                ),
                _StatChip(
                  label: 'CPU',
                  value:
                      '${profile.cpuCores} cores (${profile.recommendedThreads} threads)',
                ),
                _StatChip(
                  label: 'ABI',
                  value: profile.supportedAbis.isEmpty
                      ? 'unknown'
                      : profile.supportedAbis.first,
                ),
                _StatChip(
                  label: 'Android',
                  value: '${profile.androidVersion} (API ${profile.sdkInt})',
                ),
              ],
            ),
            if (profile.lowMemory)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  'Low memory state detected by Android. Close background apps '
                  'before loading larger models.',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.warning,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final String value;

  const _StatChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.surfaceBorder),
      ),
      child: RichText(
        text: TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textMuted,
              ),
            ),
            TextSpan(
              text: value,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModelCard extends StatelessWidget {
  final LocalModelSpec spec;
  final bool isRecommended;
  final bool isLoaded;
  final bool isSelected;
  final ModelInstallStatus status;
  final ModelDownloadProgress? progress;
  final bool isAnyDownloading;
  final bool isOnline;
  final VoidCallback onDownload;
  final VoidCallback onCancel;
  final VoidCallback onLoad;
  final VoidCallback onUnload;
  final VoidCallback onVerify;
  final VoidCallback onDelete;

  const _ModelCard({
    required this.spec,
    required this.isRecommended,
    required this.isLoaded,
    required this.isSelected,
    required this.status,
    required this.progress,
    required this.isAnyDownloading,
    required this.isOnline,
    required this.onDownload,
    required this.onCancel,
    required this.onLoad,
    required this.onUnload,
    required this.onVerify,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isDownloading = status == ModelInstallStatus.downloading;
    final isVerifying = status == ModelInstallStatus.verifying;
    final isDownloaded = status == ModelInstallStatus.downloaded;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isLoaded
              ? AppColors.success.withValues(alpha: 0.7)
              : isRecommended
                  ? AppColors.cyan.withValues(alpha: 0.45)
                  : AppColors.surfaceBorder,
          width: isLoaded ? 1.4 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            spec.name,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          if (isRecommended)
                            _Tag(
                              text: 'RECOMMENDED',
                              color: AppColors.cyan,
                            ),
                          if (isLoaded)
                            _Tag(
                              text: 'ACTIVE',
                              color: AppColors.success,
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${spec.provider} • ${spec.quantization} • ${spec.formattedSize} • ${spec.license}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              spec.summary,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'SHA-256: ${spec.sha256.substring(0, 16)}…${spec.sha256.substring(spec.sha256.length - 8)}',
              style: const TextStyle(
                fontSize: 10.5,
                color: AppColors.textMuted,
                fontFamily: 'monospace',
              ),
            ),
            if (isDownloading && progress != null) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress!.fraction > 0 ? progress!.fraction : null,
                  minHeight: 6,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                '${(progress!.downloadedBytes / (1024 * 1024)).toStringAsFixed(1)} MB / '
                '${spec.sizeMb.toStringAsFixed(1)} MB '
                '(${(progress!.fraction * 100).toStringAsFixed(1)}%)',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.cyan,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
            if (isVerifying) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(minHeight: 6),
              const SizedBox(height: 5),
              const Text(
                'Verifying SHA-256 integrity on disk…',
                style: TextStyle(fontSize: 11, color: AppColors.warning),
              ),
            ],
            if (progress?.errorMessage != null &&
                (status == ModelInstallStatus.error ||
                    status == ModelInstallStatus.corrupted)) ...[
              const SizedBox(height: 8),
              Text(
                progress!.errorMessage!,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.danger,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (isDownloading)
                  OutlinedButton.icon(
                    onPressed: onCancel,
                    icon: const Icon(Icons.pause_rounded, size: 17),
                    label: const Text('Pause'),
                  )
                else if (isDownloaded) ...[
                  if (isLoaded)
                    OutlinedButton.icon(
                      onPressed: onUnload,
                      icon: const Icon(Icons.eject_rounded, size: 17),
                      label: const Text('Unload RAM'),
                    )
                  else
                    FilledButton.icon(
                      onPressed: onLoad,
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('Load Offline'),
                    ),
                  OutlinedButton.icon(
                    onPressed: onVerify,
                    icon: const Icon(Icons.verified_outlined, size: 16),
                    label: const Text('Verify'),
                  ),
                  TextButton.icon(
                    style:
                        TextButton.styleFrom(foregroundColor: AppColors.danger),
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 17),
                    label: const Text('Delete'),
                  ),
                ] else if (!isVerifying) ...[
                  FilledButton.icon(
                    onPressed: isAnyDownloading ? null : onDownload,
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: Text(
                      status == ModelInstallStatus.corrupted
                          ? 'Re-download'
                          : isOnline
                              ? 'Download (${spec.formattedSize})'
                              : 'Needs Internet',
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;

  const _Tag({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: color,
        ),
      ),
    );
  }
}

class _BenchmarkPlanCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text(
              'POCO X7 Pro Benchmark Plan (Phase 1)',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            SizedBox(height: 6),
            Text(
              '1. Cold start time (app tap → UI interactive).\n'
              '2. Model load time (mmap init, CPU threads 4–6).\n'
              '3. Time to first token (TTFT) & decode tok/s shown on every reply.\n'
              '4. Peak RAM delta before/after Load Offline (toggle Airplane Mode).\n'
              '5. Confirm offline reply after enabling Airplane Mode.\n'
              '6. Confirm auto-unload releases RAM after idle timeout or trim.',
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
