import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/social.dart';
import '../../data/repositories/community_repository.dart';
import '../../state/providers.dart';
import '../../widgets/community_widgets.dart';
import '../../widgets/manga_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/sheets.dart';
import '../../widgets/states.dart';
import '../../widgets/rich_post_text.dart';
import '../../widgets/post_images.dart';
import '../fan_art/fan_art_widgets.dart';

void invalidateDiscussionCaches(WidgetRef ref) {
  ref.invalidate(discussionsFeedProvider);
  ref.invalidate(hotDiscussionsProvider);
  final uid = ref.read(uidProvider);
  if (uid != null) ref.invalidate(profileStatsProvider(uid));
}

class DiscussionScreen extends ConsumerStatefulWidget {
  const DiscussionScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<DiscussionScreen> createState() => _DiscussionScreenState();
}

class _DiscussionScreenState extends ConsumerState<DiscussionScreen> {
  final _reply = TextEditingController();
  final _focus = FocusNode();
  Reply? _replyTo;
  bool _sending = false;

  @override
  void dispose() {
    _reply.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _reply.text.trim();
    if (text.isEmpty) return;
    if (!await requireAuth(context, ref, reason: 'to reply')) return;
    setState(() => _sending = true);
    try {
      await ref.read(repliesProvider(widget.id).notifier).add(text, parentId: _replyTo?.id);
      _reply.clear();
      setState(() => _replyTo = null);
      ref.invalidate(discussionProvider(widget.id));
      ref.invalidate(discussionsFeedProvider);
      if (mounted) FocusScope.of(context).unfocus();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _editReply(Reply r) async {
    final ctrl = TextEditingController(text: r.body);
    final next = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit reply'),
        content: SizedBox(
          width: 480,
          child: TextField(controller: ctrl, maxLines: 6, minLines: 3, maxLength: 4000, autofocus: true),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (next == null || next.isEmpty || next == r.body) return;
    try {
      await ref.read(repliesProvider(widget.id).notifier).edit(r.id, next);
      if (mounted) showSnack(context, 'Reply updated');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _deleteReply(Reply r) async {
    if (!await confirm(context, title: 'Delete reply?', message: 'This cannot be undone.')) return;
    try {
      await ref.read(repliesProvider(widget.id).notifier).delete(r.id);
      ref.invalidate(discussionProvider(widget.id));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _deleteDiscussion(Discussion d) async {
    if (!await confirm(context, title: 'Delete discussion?', message: 'The thread and all replies will be removed permanently.')) return;
    try {
      await ref.read(discussionRepoProvider).delete(d.id, imageUrls: d.imageUrls);
      invalidateDiscussionCaches(ref);
      if (mounted) {
        showSnack(context, 'Discussion deleted');
        context.pop();
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final discussion = ref.watch(discussionProvider(widget.id));
    final replies = ref.watch(repliesProvider(widget.id));
    return Scaffold(
      appBar: AppBar(leading: const BackOrHome(), title: const Text('Discussion')),
      body: discussion.when(
        loading: () => const ListSkeleton(count: 3, height: 140),
        error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(discussionProvider(widget.id))),
        data: (d) => Column(children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(discussionProvider(widget.id));
                ref.invalidate(repliesProvider(widget.id));
              },
              child: ListView(padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xl), children: [
                MaxWidth(
                  max: 820,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Tag(d.category.label, icon: d.category.icon, color: c.accent),
                      const Spacer(),
                      ContentMenu(
                        ownerId: d.userId,
                        owner: d.author,
                        onBlocked: () => context.canPop() ? context.pop() : context.go('/community'),
                        target: ReportTarget.discussion,
                        id: d.id,
                        onShare: () => shareText(context, '"${d.title}" — a discussion on ToonBound', '/discussion/${d.id}'),
                        onEdit: () => Routes.editDiscussion(context, d.id),
                        onDelete: () => _deleteDiscussion(d),
                      ),
                    ]),
                    const SizedBox(height: Space.md),
                    Text(d.title, style: context.text.headlineMedium?.copyWith(height: 1.2)),
                    const SizedBox(height: Space.lg),
                    AuthorLine(author: d.author, time: d.createdAt, edited: d.edited),
                    if (d.isFanArt) ...[
                      const SizedBox(height: Space.md),
                      FanArtInfo(post: d, isMine: d.userId == ref.watch(uidProvider)),
                    ],
                    if (d.manga != null) ...[
                      const SizedBox(height: Space.lg),
                      Panel(
                        padding: const EdgeInsets.all(10),
                        onTap: () => Routes.manga(context, d.manga!),
                        child: Row(children: [
                          SizedBox(width: 40, child: MangaCover(manga: d.manga!, memWidth: 80)),
                          const SizedBox(width: Space.md),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('ABOUT', style: MvType.kicker(c.inkFaint)),
                              Text(d.manga!.displayTitle, style: context.text.titleSmall),
                            ]),
                          ),
                          Icon(Icons.chevron_right, color: c.inkFaint),
                        ]),
                      ),
                    ],
                    const SizedBox(height: Space.lg),
                    SpoilerGate(
                      spoiler: d.spoiler,
                      label: 'This discussion contains spoilers',
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        RichPostText(d.body, style: context.text.bodyLarge),
                        if (d.imageUrls.isNotEmpty) ...[
                          const SizedBox(height: Space.lg),
                          PostImageGrid(urls: d.imageUrls),
                        ],
                      ]),
                    ),
                    if (d.tags.isNotEmpty) ...[
                      const SizedBox(height: Space.lg),
                      Wrap(spacing: 6, runSpacing: 6, children: [for (final t in d.tags) Tag('#$t')]),
                    ],
                    const SizedBox(height: Space.md),
                    Row(children: [
                      LikeButton(kind: LikeKind.discussion, id: d.id, liked: d.likedByMe, count: d.likeCount, ownerId: d.userId),
                      const SizedBox(width: 6),
                      Icon(Icons.chat_bubble_outline_rounded, size: 17, color: c.inkMuted),
                      const SizedBox(width: 6),
                      Text('${d.replyCount} ${d.replyCount == 1 ? 'reply' : 'replies'}', style: context.text.labelMedium),
                    ]),
                    const Divider(height: Space.xxl),
                    replies.when(
                      loading: () => const ListSkeleton(count: 2, height: 80),
                      error: (e, _) => InlineError(error: e, onRetry: () => ref.invalidate(repliesProvider(widget.id))),
                      data: (list) => list.isEmpty
                          ? const EmptyState(compact: true, glyph: '返', title: 'No replies yet', message: 'Kick things off with the first reply.')
                          : Column(children: [
                              for (final r in list)
                                _ReplyTile(
                                  reply: r,
                                  parent: r.parentReplyId == null ? null : list.where((x) => x.id == r.parentReplyId).firstOrNull,
                                  spoilerThread: d.spoiler,
                                  onReply: () {
                                    setState(() => _replyTo = r);
                                    // Focus after the composer rebuilds with the "Replying to" row,
                                    // otherwise web drops focus when the field moves.
                                    WidgetsBinding.instance.addPostFrameCallback((_) {
                                      if (mounted) _focus.requestFocus();
                                    });
                                  },
                                  onEdit: () => _editReply(r),
                                  onDelete: () => _deleteReply(r),
                                ),
                            ]),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
          _Composer(
            controller: _reply,
            focus: _focus,
            sending: _sending,
            replyTo: _replyTo,
            onCancelReply: () => setState(() => _replyTo = null),
            onSend: _send,
          ),
        ]),
      ),
    );
  }
}

class _ReplyTile extends StatelessWidget {
  const _ReplyTile({required this.reply, required this.onReply, required this.onEdit, required this.onDelete, this.parent, this.spoilerThread = false});
  final Reply reply;
  final Reply? parent;
  final bool spoilerThread;
  final VoidCallback onReply;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    return Padding(
      padding: EdgeInsets.only(bottom: Space.lg, left: parent != null ? Space.xl : 0),
      child: Container(
        decoration: parent != null ? BoxDecoration(border: Border(left: BorderSide(color: c.line, width: 2))) : null,
        padding: EdgeInsets.only(left: parent != null ? Space.md : 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AuthorLine(
            author: reply.author,
            time: reply.createdAt,
            edited: reply.updatedAt.difference(reply.createdAt).inMinutes > 1,
            trailing: ContentMenu(ownerId: reply.userId, owner: reply.author, target: ReportTarget.reply, id: reply.id, onEdit: onEdit, onDelete: onDelete),
          ),
          if (parent != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 42),
              child: Row(children: [
                Icon(Icons.subdirectory_arrow_right_rounded, size: 14, color: c.inkFaint),
                const SizedBox(width: 4),
                Text(
                  'replying to @${parent!.author?.username ?? 'someone'}',
                  style: context.text.labelSmall?.copyWith(color: c.inkFaint),
                ),
              ]),
            ),
          Padding(
            padding: const EdgeInsets.only(left: 42, top: 6),
            child: RichPostText(reply.body, style: context.text.bodyMedium),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 32),
            child: Row(children: [
              LikeButton(kind: LikeKind.reply, id: reply.id, liked: reply.likedByMe, count: reply.likeCount, ownerId: reply.userId),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: c.inkMuted, minimumSize: const Size(0, 36)),
                onPressed: onReply,
                icon: const Icon(Icons.reply_rounded, size: 18),
                label: const Text('Reply'),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Composer extends ConsumerWidget {
  const _Composer({
    required this.controller,
    required this.focus,
    required this.sending,
    required this.onSend,
    required this.onCancelReply,
    this.replyTo,
  });
  final TextEditingController controller;
  final FocusNode focus;
  final bool sending;
  final VoidCallback onSend;
  final VoidCallback onCancelReply;
  final Reply? replyTo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    final signedIn = ref.watch(uidProvider) != null;
    return DecoratedBox(
      decoration: BoxDecoration(color: c.bg, border: Border(top: BorderSide(color: c.line))),
      child: SafeArea(
        top: false,
        child: MaxWidth(
          max: 860,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.sm, Space.sm),
            child: !signedIn
                ? Row(children: [
                    Expanded(child: Text('Sign in to join the conversation.', style: context.text.bodySmall)),
                    FilledButton(onPressed: () => requireAuth(context, ref, reason: 'to reply'), child: const Text('Sign in')),
                  ])
                : Column(mainAxisSize: MainAxisSize.min, children: [
                    if (replyTo != null)
                      Row(children: [
                        Icon(Icons.reply_rounded, size: 16, color: c.accent),
                        const SizedBox(width: 6),
                        Expanded(child: Text('Replying to @${replyTo!.author?.username ?? ''}', style: context.text.labelMedium)),
                        IconButton(tooltip: 'Cancel reply', onPressed: onCancelReply, icon: const Icon(Icons.close, size: 18)),
                      ]),
                    ListenableBuilder(
                      listenable: focus,
                      builder: (_, _) => focus.hasFocus
                          ? FormattingToolbar(controller: controller, focusNode: focus)
                          : const SizedBox.shrink(),
                    ),
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          focusNode: focus,
                          minLines: 1,
                          maxLines: 5,
                          maxLength: 4000,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(hintText: 'Add a reply…', counterText: '', isDense: true),
                        ),
                      ),
                      const SizedBox(width: Space.sm),
                      IconButton.filled(
                        tooltip: 'Send reply',
                        style: IconButton.styleFrom(backgroundColor: c.accent, foregroundColor: c.onAccent, minimumSize: const Size(46, 46)),
                        onPressed: sending ? null : onSend,
                        icon: sending
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.send_rounded, size: 20),
                      ),
                    ]),
                  ]),
          ),
        ),
      ),
    );
  }
}
