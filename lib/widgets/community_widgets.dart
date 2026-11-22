import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timeago/timeago.dart' as timeago;

import '../core/env.dart';
import '../core/routes.dart';
import '../core/theme/tokens.dart';
import '../data/models/social.dart';
import '../data/repositories/community_repository.dart';
import '../state/providers.dart';
import 'manga_widgets.dart';
import 'primitives.dart';
import 'rich_post_text.dart';
import 'sheets.dart';
import 'states.dart';

String ago(DateTime t) => timeago.format(t.toLocal());

class Avatar extends StatelessWidget {
  const Avatar({super.key, this.profile, this.size = 36, this.onTap});
  final Profile? profile;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final p = profile;
    final hue = ((p?.username.hashCode ?? 0) % 360).toDouble();
    final bg = HSLColor.fromAHSL(1, hue, 0.45, 0.32).toColor();
    final body = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bg,
        border: Border.all(color: c.line, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: p?.avatarUrl != null
          ? MvImage(url: p!.avatarUrl, memWidth: size.round(), fallback: _initials(p, size))
          : _initials(p, size),
    );
    final labelled = Semantics(label: p == null ? 'Avatar' : '${p.name} avatar', image: true, child: body);
    if (onTap == null) return labelled;
    return GestureDetector(onTap: onTap, child: MouseRegion(cursor: SystemMouseCursors.click, child: labelled));
  }

  Widget _initials(Profile? p, double size) => Center(
        child: Text(p?.initials ?? '?',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.36)),
      );
}

/// Author line: avatar · name · @username · time.
class AuthorLine extends StatelessWidget {
  const AuthorLine({super.key, required this.author, required this.time, this.edited = false, this.trailing});
  final Profile? author;
  final DateTime time;
  final bool edited;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    void open() {
      if (author != null) Routes.user(context, author!.username);
    }

    return Row(children: [
      Avatar(profile: author, size: 32, onTap: open),
      const SizedBox(width: 10),
      Expanded(
        child: GestureDetector(
          onTap: open,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(author?.name ?? 'Deleted user', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
            Text(
              '@${author?.username ?? 'unknown'} · ${ago(time)}${edited ? ' · edited' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall?.copyWith(color: context.mv.inkFaint),
            ),
          ]),
        ),
      ),
      ?trailing,
    ]);
  }
}

/// Hides spoiler content until explicitly revealed.
class SpoilerGate extends StatefulWidget {
  const SpoilerGate({super.key, required this.spoiler, required this.child, this.label = 'This contains spoilers'});
  final bool spoiler;
  final Widget child;
  final String label;

  @override
  State<SpoilerGate> createState() => _SpoilerGateState();
}

class _SpoilerGateState extends State<SpoilerGate> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.spoiler || _revealed) return widget.child;
    final c = context.mv;
    return Material(
      color: c.surfaceHigh,
      shape: RoundedRectangleBorder(borderRadius: Radii.r6, side: BorderSide(color: c.accent.withValues(alpha: 0.4))),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() => _revealed = true),
        child: Stack(children: [
          Positioned.fill(child: Halftone(color: c.accent.withValues(alpha: 0.12), fade: HalftoneFade.none, spacing: 6, maxRadius: 1.2)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.lg),
            child: Row(children: [
              Icon(Icons.visibility_off_outlined, color: c.accent),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(widget.label, style: context.text.titleSmall),
                  Text('Tap to reveal', style: context.text.bodySmall),
                ]),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Animated like toggle backed by the shared [likeStoreProvider].
class LikeButton extends ConsumerWidget {
  const LikeButton({super.key, required this.kind, required this.id, required this.liked, required this.count, this.ownerId});
  final LikeKind kind;
  final String id;
  final bool liked;
  final int count;
  final String? ownerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    final s = ref.watch(likeStoreProvider.select((m) => m[LikeStore.key(kind, id)])) ?? LikeState(liked, count);
    final isOwn = ownerId != null && ownerId == ref.watch(uidProvider);
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: s.liked ? c.accent : c.inkMuted,
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 10),
      ),
      onPressed: isOwn
          ? null
          : () async {
              if (!await requireAuth(context, ref, reason: 'to like posts')) return;
              HapticFeedback.lightImpact();
              try {
                await ref.read(likeStoreProvider.notifier).toggle(kind, id, s);
              } catch (e) {
                if (context.mounted) showError(context, e);
              }
            },
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        AnimatedSwitcher(
          duration: Motion.base,
          transitionBuilder: (w, a) => ScaleTransition(
            scale: TweenSequence([
              TweenSequenceItem(tween: Tween(begin: 0.4, end: 1.25), weight: 60),
              TweenSequenceItem(tween: Tween(begin: 1.25, end: 1.0), weight: 40),
            ]).animate(a),
            child: w,
          ),
          child: Icon(s.liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              key: ValueKey(s.liked), size: 18, color: isOwn ? c.inkFaint : null),
        ),
        const SizedBox(width: 6),
        Text(compactNumber(s.count), style: context.text.labelMedium?.copyWith(color: s.liked ? c.accent : (isOwn ? c.inkFaint : c.inkMuted))),
      ]),
    );
  }
}

class RatingPill extends StatelessWidget {
  const RatingPill(this.rating, {super.key});
  final int rating;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final color = Color.lerp(c.gold, c.accent, (rating - 1) / 9)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: Radii.r4, border: Border.all(color: color.withValues(alpha: 0.5))),
      child: Text('$rating/10', style: context.text.labelSmall?.copyWith(color: color, fontWeight: FontWeight.w900)),
    );
  }
}

/// Overflow menu for user-generated content.
class ContentMenu extends ConsumerWidget {
  const ContentMenu({super.key, required this.ownerId, required this.target, required this.id, this.owner, this.onEdit, this.onDelete, this.onShare, this.onBlocked});
  final String ownerId;
  final ReportTarget target;
  final String id;

  /// Author of the content; enables "Block @username".
  final Profile? owner;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onShare;

  /// Called after the author is blocked (e.g. to leave a thread that is now hidden).
  final VoidCallback? onBlocked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = ref.watch(uidProvider) == ownerId;
    return PopupMenuButton<String>(
      tooltip: 'More',
      icon: Icon(Icons.more_horiz, color: context.mv.inkMuted),
      onSelected: (v) {
        switch (v) {
          case 'edit':
            onEdit?.call();
          case 'delete':
            onDelete?.call();
          case 'share':
            onShare?.call();
          case 'report':
            showReportSheet(context, ref, target, id);
          case 'block':
            if (owner != null) {
              blockUser(context, ref, owner!).then((ok) {
                if (ok) onBlocked?.call();
              });
            }
        }
      },
      itemBuilder: (_) => [
        if (onShare != null) const PopupMenuItem(value: 'share', child: _MenuRow(Icons.ios_share, 'Share')),
        if (mine && onEdit != null) const PopupMenuItem(value: 'edit', child: _MenuRow(Icons.edit_outlined, 'Edit')),
        if (mine && onDelete != null) const PopupMenuItem(value: 'delete', child: _MenuRow(Icons.delete_outline, 'Delete')),
        if (!mine) const PopupMenuItem(value: 'report', child: _MenuRow(Icons.flag_outlined, 'Report')),
        if (!mine && owner != null)
          PopupMenuItem(value: 'block', child: _MenuRow(Icons.block_rounded, 'Block @${owner!.username}')),
      ],
    );
  }
}

/// Confirms and blocks [p]: their posts disappear for you and they can no
/// longer notify you. Returns true when the block went through.
Future<bool> blockUser(BuildContext context, WidgetRef ref, Profile p) async {
  if (!await requireAuth(context, ref, reason: 'to block readers')) return false;
  if (!context.mounted) return false;
  final ok = await confirm(
    context,
    title: 'Block @${p.username}?',
    message: "You won't see their reviews, discussions or replies, and they can't send you notifications. "
        "Any follow between you is removed. They aren't told. You can unblock them in Settings.",
    action: 'Block',
  );
  if (!ok) return false;
  try {
    await ref.read(blockedUsersProvider.notifier).block(p);
    if (context.mounted) showSnack(context, 'Blocked @${p.username}');
    return true;
  } catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
}

Future<void> unblockUser(BuildContext context, WidgetRef ref, Profile p) async {
  try {
    await ref.read(blockedUsersProvider.notifier).unblock(p.id);
    if (context.mounted) showSnack(context, 'Unblocked @${p.username}');
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(children: [Icon(icon, size: 18), const SizedBox(width: 12), Text(label)]);
}

/// Review card used in feeds, manga details and profiles.
class ReviewCard extends ConsumerWidget {
  const ReviewCard({super.key, required this.review, this.showManga = false, this.onDeleted, this.expanded = false});
  final Review review;
  final bool showManga;
  final bool expanded;
  final VoidCallback? onDeleted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    final r = review;
    return Panel(
      onTap: expanded ? null : () => Routes.review(context, r.id),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AuthorLine(
          author: r.author,
          time: r.createdAt,
          edited: r.edited,
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            RatingPill(r.rating),
            ContentMenu(
              ownerId: r.userId,
              owner: r.author,
              target: ReportTarget.review,
              id: r.id,
              onShare: () => shareText(context, 'Review of ${r.manga?.displayTitle ?? 'a manga'} on ToonBound: "${r.title}"', '/review/${r.id}'),
              onEdit: () => Routes.writeReview(context, editId: r.id, manga: r.manga),
              onDelete: () async {
                if (!await confirm(context, title: 'Delete review?', message: 'Your review and its likes will be removed permanently. Your rating stays.')) return;
                try {
                  await ref.read(reviewRepoProvider).delete(r.id);
                  onDeleted?.call();
                  if (context.mounted) showSnack(context, 'Review deleted');
                } catch (e) {
                  if (context.mounted) showError(context, e);
                }
              },
            ),
          ]),
        ),
        if (showManga && r.manga != null) ...[
          const SizedBox(height: Space.md),
          InkWell(
            onTap: () => Routes.manga(context, r.manga!),
            child: Row(children: [
              SizedBox(width: 34, child: MangaCover(manga: r.manga!, memWidth: 70)),
              const SizedBox(width: 10),
              Expanded(child: Text(r.manga!.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.labelLarge?.copyWith(color: c.inkMuted))),
            ]),
          ),
        ],
        const SizedBox(height: Space.md),
        Text(r.title, style: context.text.titleLarge),
        const SizedBox(height: Space.sm),
        SpoilerGate(
          spoiler: r.spoiler,
          label: 'This review contains spoilers',
          child: RichPostText(
            r.body,
            maxLines: expanded ? null : 5,
            style: context.text.bodyMedium?.copyWith(color: c.ink.withValues(alpha: 0.88)),
          ),
        ),
        const SizedBox(height: Space.sm),
        Row(children: [
          LikeButton(kind: LikeKind.review, id: r.id, liked: r.likedByMe, count: r.likeCount, ownerId: r.userId),
          if (r.spoiler) ...[const SizedBox(width: 6), Tag('Spoilers', color: c.accent, icon: Icons.warning_amber_rounded)],
          const Spacer(),
          if (!expanded) Text('Read more', style: context.text.labelMedium?.copyWith(color: c.accent)),
        ]),
      ]),
    );
  }
}

/// Discussion feed card.
class DiscussionCard extends StatelessWidget {
  const DiscussionCard({super.key, required this.discussion});
  final Discussion discussion;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final d = discussion;
    return Panel(
      onTap: () => Routes.discussion(context, d.id),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Tag(d.category.label, icon: d.category.icon, color: c.accent),
          if (d.spoiler) ...[const SizedBox(width: 6), Tag('Spoilers', color: c.gold, icon: Icons.visibility_off_outlined)],
          const Spacer(),
          Text(ago(d.createdAt), style: context.text.labelSmall?.copyWith(color: c.inkFaint)),
        ]),
        const SizedBox(height: Space.md),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleLarge?.copyWith(height: 1.25)),
              const SizedBox(height: 6),
              if (d.spoiler)
                Text('Preview hidden — open to reveal spoilers.', style: context.text.bodySmall?.copyWith(fontStyle: FontStyle.italic))
              else
                Text(stripPostMarkup(d.body), maxLines: 3, overflow: TextOverflow.ellipsis, style: context.text.bodyMedium?.copyWith(color: c.inkMuted)),
            ]),
          ),
          if (d.manga != null) ...[
            const SizedBox(width: Space.md),
            SizedBox(width: 52, child: MangaCover(manga: d.manga!, memWidth: 100)),
          ],
        ]),
        if (d.tags.isNotEmpty) ...[
          const SizedBox(height: Space.md),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final t in d.tags) Tag('#$t')]),
        ],
        const SizedBox(height: Space.md),
        Row(children: [
          Avatar(profile: d.author, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Text(d.author?.name ?? 'Deleted user',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.labelMedium?.copyWith(color: c.ink)),
          ),
          if (d.imageUrls.isNotEmpty) ...[
            Semantics(
              label: '${d.imageUrls.length} image${d.imageUrls.length == 1 ? '' : 's'}',
              child: ExcludeSemantics(
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.image_outlined, size: 17, color: c.inkMuted),
                  const SizedBox(width: 4),
                  Text('${d.imageUrls.length}', style: context.text.labelMedium),
                ]),
              ),
            ),
            const SizedBox(width: Space.sm),
          ],
          LikeButton(kind: LikeKind.discussion, id: d.id, liked: d.likedByMe, count: d.likeCount, ownerId: d.userId),
          Icon(Icons.chat_bubble_outline_rounded, size: 17, color: c.inkMuted),
          const SizedBox(width: 6),
          Text(compactNumber(d.replyCount), style: context.text.labelMedium),
          const SizedBox(width: 6),
        ]),
      ]),
    );
  }
}

/// Uses the platform share sheet (or clipboard fallback on desktop web).
Future<void> shareText(BuildContext context, String text, String path) async {
  final link = webLink(path);
  final payload = link == null ? text : '$text\n$link';
  try {
    await sharePlatform(payload);
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: payload));
    if (context.mounted) showSnack(context, 'Copied to clipboard');
  }
}

/// Shareable link for a path: the running web origin, or PUBLIC_WEB_URL if configured.
String? webLink(String path) {
  final base = Uri.base;
  if (base.scheme.startsWith('http')) return '${base.origin}/#$path';
  if (Env.publicWebUrl.isNotEmpty) return '${Env.publicWebUrl}/#$path';
  return null;
}

typedef SharePlatform = Future<void> Function(String text);

/// Overridden in main.dart with share_plus; kept as a hook so widgets stay testable.
SharePlatform sharePlatform = (text) async => Clipboard.setData(ClipboardData(text: text));
