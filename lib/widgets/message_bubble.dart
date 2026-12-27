import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/conversation_models.dart';
import '../theme/app_theme.dart';

class MessageBubble extends StatelessWidget {
  final ChatMessage message;
  final String assistantName;

  const MessageBubble({
    super.key,
    required this.message,
    required this.assistantName,
  });

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == MessageRole.user;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.84,
        ),
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 14),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
        decoration: BoxDecoration(
          color: message.isError
              ? AppColors.danger.withValues(alpha: 0.14)
              : isUser
                  ? AppColors.blue.withValues(alpha: 0.22)
                  : AppColors.surfaceElevated,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(isUser ? 18 : 5),
            bottomRight: Radius.circular(isUser ? 5 : 18),
          ),
          border: Border.all(
            color: message.isError
                ? AppColors.danger.withValues(alpha: 0.5)
                : isUser
                    ? AppColors.cyan.withValues(alpha: 0.35)
                    : AppColors.surfaceBorder,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isUser)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      message.isError
                          ? Icons.warning_amber_rounded
                          : Icons.memory_rounded,
                      size: 13,
                      color: message.isError
                          ? AppColors.danger
                          : AppColors.cyan,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      assistantName,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.4,
                        color: message.isError
                            ? AppColors.danger
                            : AppColors.cyan,
                      ),
                    ),
                  ],
                ),
              ),
            SelectableText(
              message.isStreaming && message.content.isEmpty
                  ? 'Thinking…'
                  : message.isStreaming
                      ? '${message.content} ▍'
                      : message.content,
              style: TextStyle(
                fontSize: 15,
                height: 1.45,
                color: message.isError
                    ? AppColors.textPrimary
                    : AppColors.textPrimary,
              ),
            ),
            if (!isUser && !message.isStreaming && message.content.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (message.tokensPerSecond != null)
                      _MetricTag(
                        label:
                            '${message.tokensPerSecond!.toStringAsFixed(1)} tok/s',
                      ),
                    if (message.ttftMs != null) ...[
                      const SizedBox(width: 6),
                      _MetricTag(label: 'TTFT ${message.ttftMs}ms'),
                    ],
                    const SizedBox(width: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        Clipboard.setData(
                          ClipboardData(text: message.content),
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Copied to clipboard.'),
                            duration: Duration(seconds: 1),
                          ),
                        );
                      },
                      child: const Padding(
                        padding: EdgeInsets.all(3),
                        child: Icon(
                          Icons.copy_rounded,
                          size: 14,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MetricTag extends StatelessWidget {
  final String label;

  const _MetricTag({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.surfaceBorder),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 10,
          color: AppColors.textSecondary,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
