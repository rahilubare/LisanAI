import 'package:material_ui/material_ui.dart';

import '../models/conversation_models.dart';
import '../theme/app_theme.dart';

class ConversationDrawer extends StatelessWidget {
  final String assistantName;
  final List<Conversation> conversations;
  final Conversation? activeConversation;
  final VoidCallback onNewChat;
  final ValueChanged<Conversation> onSelect;
  final ValueChanged<String> onDelete;
  final VoidCallback onClearAll;

  const ConversationDrawer({
    super.key,
    required this.assistantName,
    required this.conversations,
    required this.activeConversation,
    required this.onNewChat,
    required this.onSelect,
    required this.onDelete,
    required this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: AppColors.surface,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 12),
              child: Row(
                children: [
                  const Icon(
                    Icons.shield_outlined,
                    color: AppColors.cyan,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          assistantName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const Text(
                          'Local SQLite History',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    onNewChat();
                  },
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('New Local Chat'),
                ),
              ),
            ),
            const Divider(height: 20),
            Expanded(
              child: conversations.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'No saved conversations yet.\nAll chats stay strictly on this phone.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: conversations.length,
                      itemBuilder: (context, index) {
                        final conv = conversations[index];
                        final selected = conv.id == activeConversation?.id;
                        return ListTile(
                          selected: selected,
                          selectedTileColor:
                              AppColors.cyan.withValues(alpha: 0.1),
                          dense: true,
                          leading: Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 18,
                            color: selected
                                ? AppColors.cyan
                                : AppColors.textSecondary,
                          ),
                          title: Text(
                            conv.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: selected
                                  ? AppColors.cyan
                                  : AppColors.textPrimary,
                              fontWeight:
                                  selected ? FontWeight.w600 : FontWeight.w400,
                            ),
                          ),
                          subtitle: Text(
                            _formatDate(conv.updatedAt),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                          trailing: IconButton(
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: AppColors.textMuted,
                            ),
                            tooltip: 'Delete conversation',
                            onPressed: () => onDelete(conv.id),
                          ),
                          onTap: () {
                            Navigator.pop(context);
                            onSelect(conv);
                          },
                        );
                      },
                    ),
            ),
            if (conversations.isNotEmpty) ...[
              const Divider(),
              ListTile(
                leading: const Icon(
                  Icons.delete_sweep_outlined,
                  color: AppColors.danger,
                ),
                title: const Text(
                  'Delete All Local History',
                  style: TextStyle(
                    color: AppColors.danger,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                onTap: () {
                  Navigator.pop(context);
                  onClearAll();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final sameDay =
        dt.year == now.year && dt.month == now.month && dt.day == now.day;
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    if (sameDay) return 'Today $hh:$mm';
    return '${dt.day}/${dt.month}/${dt.year} $hh:$mm';
  }
}
