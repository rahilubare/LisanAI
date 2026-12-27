import 'package:material_ui/material_ui.dart';

import '../models/assistant_models.dart';
import '../theme/app_theme.dart';

class ModelStatusBanner extends StatelessWidget {
  final LocalModelSpec selectedModel;
  final ModelInstallStatus status;
  final bool isLoaded;
  final bool isOnline;
  final ModelDownloadProgress? progress;
  final VoidCallback onManageModels;

  const ModelStatusBanner({
    super.key,
    required this.selectedModel,
    required this.status,
    required this.isLoaded,
    required this.isOnline,
    this.progress,
    required this.onManageModels,
  });

  @override
  Widget build(BuildContext context) {
    final (Color dotColor, String title, String subtitle, String actionLabel) =
        switch ((isLoaded, status)) {
      (true, _) => (
          AppColors.success,
          '${selectedModel.name} • Ready Offline',
          'On-device llama.cpp • Zero cloud calls',
          'Models',
        ),
      (false, ModelInstallStatus.downloading) => (
          AppColors.cyan,
          'Downloading ${selectedModel.name}…',
          '${((progress?.fraction ?? 0) * 100).toStringAsFixed(0)}% '
              '• Internet required for initial setup',
          'View',
        ),
      (false, ModelInstallStatus.verifying) => (
          AppColors.warning,
          'Verifying SHA-256 Integrity…',
          selectedModel.filename,
          'View',
        ),
      (false, ModelInstallStatus.downloaded) => (
          AppColors.warning,
          '${selectedModel.name} • Downloaded',
          'Tap to load into RAM for offline chat',
          'Load',
        ),
      _ => (
          AppColors.warning,
          'Local Model Required',
          isOnline
              ? 'Download ${selectedModel.formattedSize} (${selectedModel.quantization}) to start'
              : 'Offline — connect to internet once to download a model',
          'Setup',
        ),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
      child: InkWell(
        onTap: onManageModels,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.surfaceBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: dotColor.withValues(alpha: 0.6),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          subtitle,
                          maxLines: 1,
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
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.cyan.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.cyan.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      actionLabel,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.cyan,
                      ),
                    ),
                  ),
                ],
              ),
              if (status == ModelInstallStatus.downloading && progress != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress!.fraction > 0 ? progress!.fraction : null,
                      minHeight: 4,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
