import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/backend.dart';
import '../../core/routes.dart';
import '../../core/theme/tokens.dart';
import '../../state/providers.dart';
import '../../widgets/community_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/rich_post_text.dart';
import '../../widgets/sheets.dart';
import '../../widgets/states.dart';

/// One reported entity in the moderation queue.
class QueueItem {
  QueueItem(this.m);
  final Map<String, dynamic> m;

  String get type => m['entity_type'] as String;
  String get id => m['entity_id'] as String;
  int get reportCount => (m['report_count'] as num).toInt();
  List<String> get reasons => ((m['reasons'] as List?) ?? const []).cast<String>();
  List<String> get details => ((m['details'] as List?) ?? const []).cast<String>();
  DateTime get latestAt => DateTime.parse(m['latest_at'] as String);
  String get reportStatus => m['report_status'] as String;
  String? get contentStatus => m['content_status'] as String?;
  String? get authorUsername => m['author_username'] as String?;
  String? get title => m['title'] as String?;
  String get preview => (m['preview'] as String?) ?? '';
  String? get discussionId => m['discussion_id'] as String?;
  bool get missing => contentStatus == null; // deleted by its author since the report
}

class ModerationRepository {
  Future<List<QueueItem>> queue({bool includeResolved = false}) => guard(() async {
        final rows = await sb.rpc('moderation_queue', params: {'include_resolved': includeResolved, 'max_rows': 200});
        return [for (final r in (rows as List)) QueueItem(Map<String, dynamic>.from(r as Map))];
      });

  Future<void> act(String type, String id, String action, {String? note}) => guard(() async {
        await sb.rpc('moderate', params: {'p_type': type, 'p_id': id, 'p_action': action, 'p_note': note});
      });
}

final moderationRepoProvider = Provider((ref) => ModerationRepository());

class _ShowResolved extends Notifier<bool> {
  @override
  bool build() => false;
  void set(bool v) => state = v;
}

final _showResolvedProvider = NotifierProvider<_ShowResolved, bool>(_ShowResolved.new);

final moderationQueueProvider = FutureProvider.autoDispose<List<QueueItem>>((ref) {
  final resolved = ref.watch(_showResolvedProvider);
  return ref.watch(moderationRepoProvider).queue(includeResolved: resolved);
});

class ModerationScreen extends ConsumerWidget {
  const ModerationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(myProfileProvider);
    if (me == null || !me.isModerator) {
      return Scaffold(
        appBar: AppBar(leading: const BackOrHome(), title: const Text('Moderation')),
        body: const EmptyState(icon: Icons.lock_outline, title: 'Moderators only', message: 'This area is for the moderation team.'),
      );
    }
    final queue = ref.watch(moderationQueueProvider);
    final showResolved = ref.watch(_showResolvedProvider);
    return Scaffold(
      appBar: AppBar(
        leading: const BackOrHome(),
        title: const Text('Moderation'),
        actions: [
          IconButton(tooltip: 'Refresh', onPressed: () => ref.invalidate(moderationQueueProvider), icon: const Icon(Icons.refresh)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(moderationQueueProvider.future),
        child: ListView(padding: const EdgeInsets.symmetric(vertical: Space.md), children: [
          MaxWidth(
            max: 860,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Wrap(spacing: 8, children: [
                  ChoiceChip(label: const Text('Open'), selected: !showResolved, onSelected: (_) => ref.read(_showResolvedProvider.notifier).set(false)),
                  ChoiceChip(label: const Text('All reports'), selected: showResolved, onSelected: (_) => ref.read(_showResolvedProvider.notifier).set(true)),
                ]),
                const SizedBox(height: Space.md),
                queue.when(
                  loading: () => const ListSkeleton(count: 4),
                  error: (e, _) => InlineError(error: e, onRetry: () => ref.invalidate(moderationQueueProvider)),
                  data: (items) => items.isEmpty
                      ? const EmptyState(icon: Icons.verified_outlined, title: 'Queue is clear', message: 'No open reports right now.')
                      : Column(children: [for (final it in items) _QueueCard(item: it)]),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _QueueCard extends ConsumerStatefulWidget {
  const _QueueCard({required this.item});
  final QueueItem item;

  @override
  ConsumerState<_QueueCard> createState() => _QueueCardState();
}

class _QueueCardState extends ConsumerState<_QueueCard> {
  bool _busy = false;

  Future<void> _act(String action) async {
    final it = widget.item;
    final labels = {
      'hide': 'Hide this content? Only the author and moderators will see it.',
      'remove': 'Remove this content? It stays in the database for appeals but nobody else sees it.',
      'restore': 'Restore this content so everyone can see it again?',
      'dismiss': 'Dismiss these reports without action?',
      'suspend': 'Suspend @${it.authorUsername ?? 'this user'} from posting?',
      'unsuspend': 'Lift the suspension for @${it.authorUsername ?? 'this user'}?',
    };
    final ok = await confirm(context, title: 'Confirm', message: labels[action]!, action: action[0].toUpperCase() + action.substring(1));
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(moderationRepoProvider).act(it.type, it.id, action);
      ref.invalidate(moderationQueueProvider);
      if (mounted) showSnack(context, 'Done');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _open() {
    final it = widget.item;
    switch (it.type) {
      case 'review':
        Routes.review(context, it.id);
      case 'discussion':
        Routes.discussion(context, it.id);
      case 'reply':
        if (it.discussionId != null) Routes.discussion(context, it.discussionId!);
      case 'profile':
        if (it.authorUsername != null) Routes.user(context, it.authorUsername!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final it = widget.item;
    final isProfile = it.type == 'profile';
    final status = it.contentStatus;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Tag(it.type.toUpperCase(), color: c.accent),
            const SizedBox(width: 6),
            Tag('${it.reportCount} report${it.reportCount == 1 ? '' : 's'}', color: c.danger),
            const SizedBox(width: 6),
            if (status != null && status != 'visible') Tag(isProfile ? 'suspended' : status, color: c.gold),
            if (it.reportStatus != 'open') Tag(it.reportStatus, color: c.inkFaint),
            const Spacer(),
            Text(ago(it.latestAt), style: context.text.labelSmall),
          ]),
          const SizedBox(height: Space.sm),
          if (it.title != null) Text(it.title!, style: context.text.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
          if (it.authorUsername != null) Text('by @${it.authorUsername}', style: context.text.labelMedium?.copyWith(color: c.inkMuted)),
          const SizedBox(height: 6),
          if (it.missing)
            Text('The content was deleted by its author.', style: context.text.bodySmall?.copyWith(fontStyle: FontStyle.italic))
          else if (it.preview.isNotEmpty)
            Text(stripPostMarkup(it.preview), maxLines: 5, overflow: TextOverflow.ellipsis, style: context.text.bodySmall?.copyWith(color: c.ink)),
          const SizedBox(height: Space.sm),
          Text('Reasons: ${it.reasons.map((r) => r.replaceAll('_', ' ')).join(', ')}', style: context.text.labelSmall),
          for (final d in it.details) Text('“$d”', style: context.text.labelSmall?.copyWith(fontStyle: FontStyle.italic)),
          const SizedBox(height: Space.sm),
          if (_busy)
            const LinearProgressIndicator()
          else
            Wrap(spacing: 6, runSpacing: 6, children: [
              // Direct messages can't be opened: moderators see only the reported message.
              if (!it.missing && it.type != 'message') OutlinedButton.icon(onPressed: _open, icon: const Icon(Icons.open_in_new, size: 16), label: const Text('Open')),
              if (!it.missing && !isProfile && status == 'visible') ...[
                if (it.type != 'message') OutlinedButton(onPressed: () => _act('hide'), child: const Text('Hide')),
                FilledButton.tonal(onPressed: () => _act('remove'), child: const Text('Remove')),
              ],
              if (!it.missing && !isProfile && status != 'visible') OutlinedButton(onPressed: () => _act('restore'), child: const Text('Restore')),
              if (isProfile && !it.missing)
                status == 'visible'
                    ? FilledButton.tonal(onPressed: () => _act('suspend'), child: const Text('Suspend'))
                    : OutlinedButton(onPressed: () => _act('unsuspend'), child: const Text('Unsuspend')),
              if (it.reportStatus == 'open') TextButton(onPressed: () => _act('dismiss'), child: const Text('Dismiss')),
            ]),
        ]),
      ),
    );
  }
}
