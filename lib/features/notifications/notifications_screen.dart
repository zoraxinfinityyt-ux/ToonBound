import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routes.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/social.dart';
import '../../state/providers.dart';
import '../../widgets/community_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/sheets.dart';
import '../../widgets/states.dart';
import '../../widgets/rich_post_text.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    final list = ref.watch(notificationsProvider);
    final n = ref.read(notificationsProvider.notifier);
    final hasUnread = (list.value ?? const []).any((x) => !x.isRead);
    return Scaffold(
      appBar: AppBar(leading: const BackOrHome(), 
        title: const Text('Notifications'),
        actions: [
          if (hasUnread)
            TextButton(
              onPressed: () async {
                try {
                  await n.markAllRead();
                } catch (e) {
                  if (context.mounted) showError(context, e);
                }
              },
              child: const Text('Mark all read'),
            ),
          if ((list.value ?? const []).isNotEmpty)
            IconButton(
              tooltip: 'Clear all',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () async {
                if (!await confirm(context, title: 'Clear notifications?', message: 'All notifications will be removed.', action: 'Clear')) return;
                try {
                  await n.clearAll();
                } catch (e) {
                  if (context.mounted) showError(context, e);
                }
              },
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(notificationsProvider.future),
        child: list.when(
          loading: () => const ListSkeleton(count: 6, height: 64),
          error: (e, _) => ListView(children: [ErrorState(error: e, onRetry: () => ref.invalidate(notificationsProvider))]),
          data: (items) => items.isEmpty
              ? ListView(children: const [
                  EmptyState(
                    glyph: '静',
                    title: 'All quiet',
                    message: 'Likes, replies and new followers will show up here.',
                  ),
                ])
              : MaxWidth(
                  max: 760,
                  child: ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, _) => Divider(color: c.line, height: 1),
                    itemBuilder: (_, i) => _NotificationTile(item: items[i]),
                  ),
                ),
        ),
      ),
    );
  }
}

class _NotificationTile extends ConsumerWidget {
  const _NotificationTile({required this.item});
  final AppNotification item;

  IconData get _icon => switch (item.type) {
        NotificationType.reviewLike || NotificationType.discussionLike || NotificationType.replyLike => Icons.favorite_rounded,
        NotificationType.discussionReply || NotificationType.replyReply => Icons.chat_bubble_rounded,
        NotificationType.follow => Icons.person_add_alt_1_rounded,
        NotificationType.mention => Icons.alternate_email_rounded,
      };

  void _open(BuildContext context) {
    switch (item.type) {
      case NotificationType.reviewLike:
        if (item.entityId != null) Routes.review(context, item.entityId!);
      case NotificationType.discussionLike || NotificationType.discussionReply || NotificationType.replyReply || NotificationType.replyLike || NotificationType.mention:
        if (item.entityId != null) Routes.discussion(context, item.entityId!);
      case NotificationType.follow:
        if (item.actor != null) Routes.user(context, item.actor!.username);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    final unread = !item.isRead;
    return Material(
      color: unread ? c.accentSoft.withValues(alpha: 0.12) : Colors.transparent,
      child: InkWell(
        onTap: () {
          if (unread) ref.read(notificationsProvider.notifier).markRead(item.id).catchError((_) {});
          _open(context);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter, vertical: Space.md),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Stack(clipBehavior: Clip.none, children: [
              Avatar(profile: item.actor, size: 40),
              Positioned(
                right: -4,
                bottom: -4,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle, border: Border.all(color: c.bg, width: 2)),
                  child: Icon(_icon, size: 11, color: c.onAccent),
                ),
              ),
            ]),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                RichText(
                  text: TextSpan(style: context.text.bodyMedium, children: [
                    TextSpan(text: item.actor?.name ?? 'Someone', style: const TextStyle(fontWeight: FontWeight.w800)),
                    TextSpan(text: ' ${item.verb}'),
                  ]),
                ),
                if (item.preview?.isNotEmpty ?? false)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('"${stripPostMarkup(item.preview!)}"', maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                  ),
                const SizedBox(height: 4),
                Text(ago(item.createdAt), style: context.text.labelSmall?.copyWith(color: c.inkFaint)),
              ]),
            ),
            if (unread) Container(width: 8, height: 8, margin: const EdgeInsets.only(top: 6), decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle)),
          ]),
        ),
      ),
    );
  }
}
