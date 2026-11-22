import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/routes.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/manga.dart';
import '../../data/repositories/shelf_repository.dart';
import '../../state/providers.dart';
import '../../widgets/community_widgets.dart';
import '../../widgets/manga_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/sheets.dart';
import '../../widgets/states.dart';

/// A small fanned stack of a shelf's first covers.
class ShelfCoverStack extends StatelessWidget {
  const ShelfCoverStack({super.key, required this.shelf, this.width = 120});
  final Shelf shelf;
  final double width;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final covers = shelf.items.take(3).toList();
    final h = width * 1.1;
    if (covers.isEmpty) {
      return Container(
        width: width,
        height: h,
        decoration: BoxDecoration(color: c.surfaceHigh, borderRadius: Radii.r6, border: Border.all(color: c.line)),
        child: Icon(Icons.bookmarks_outlined, color: c.inkFaint),
      );
    }
    final cw = width * 0.62;
    return SizedBox(
      width: width,
      height: h,
      child: Stack(children: [
        for (var i = covers.length - 1; i >= 0; i--)
          Positioned(
            left: i * (width - cw) / 2,
            top: i * 6.0,
            width: cw,
            child: Transform.rotate(
              angle: (i - 1) * 0.05,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: Radii.r6,
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 3))],
                ),
                child: MangaCover(manga: covers[i], memWidth: 140),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Create or edit a shelf. Returns true when saved.
Future<bool> showShelfEditor(BuildContext context, WidgetRef ref, {Shelf? shelf}) async {
  final name = TextEditingController(text: shelf?.name ?? '');
  final desc = TextEditingController(text: shelf?.description ?? '');
  var isPublic = shelf?.isPublic ?? true;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      return Padding(
        padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, MediaQuery.viewInsetsOf(ctx).bottom + Space.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(shelf == null ? 'New shelf' : 'Edit shelf', style: ctx.text.headlineSmall),
          const SizedBox(height: Space.lg),
          TextField(controller: name, maxLength: 60, autofocus: shelf == null, decoration: const InputDecoration(labelText: 'Name', hintText: 'e.g. Comfort reads')),
          const SizedBox(height: Space.sm),
          TextField(controller: desc, maxLength: 280, maxLines: 3, decoration: const InputDecoration(labelText: 'Description (optional)')),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: isPublic,
            onChanged: (v) => set(() => isPublic = v),
            title: const Text('Public'),
            subtitle: Text('Shown on your profile and shareable by link.', style: ctx.text.bodySmall),
          ),
          const SizedBox(height: Space.sm),
          FilledButton(
            onPressed: () async {
              if (name.text.trim().isEmpty) return;
              try {
                final repo = ref.read(shelfRepoProvider);
                if (shelf == null) {
                  await repo.create(name: name.text, description: desc.text, isPublic: isPublic);
                } else {
                  await repo.update(shelf.id, name: name.text, description: desc.text, isPublic: isPublic);
                }
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) showError(ctx, e);
              }
            },
            child: Text(shelf == null ? 'Create shelf' : 'Save'),
          ),
        ]),
      );
    }),
  );
  if (saved == true) invalidateShelves(ref);
  return saved == true;
}

/// "Add to shelf" from a manga page: toggle membership in each of your shelves.
Future<void> showAddToShelfSheet(BuildContext context, WidgetRef ref, Manga manga) async {
  if (!await requireAuth(context, ref, reason: 'to make shelves')) return;
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _AddToShelfSheet(manga: manga),
  );
}

class _AddToShelfSheet extends ConsumerWidget {
  const _AddToShelfSheet({required this.manga});
  final Manga manga;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(uidProvider)!;
    final shelves = ref.watch(shelvesForUserProvider(uid));
    final inShelves = ref.watch(shelvesContainingProvider(manga.id)).value ?? const <String>{};
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.md, Space.sm),
            child: Row(children: [
              Expanded(child: Text('Add to shelf', style: context.text.headlineSmall)),
              TextButton.icon(
                onPressed: () => showShelfEditor(context, ref),
                icon: const Icon(Icons.add),
                label: const Text('New shelf'),
              ),
            ]),
          ),
          Flexible(
            child: shelves.when(
              loading: () => const ListSkeleton(count: 3, height: 56),
              error: (e, _) => ErrorState(error: e, compact: true, onRetry: () => ref.invalidate(shelvesForUserProvider(uid))),
              data: (list) => list.isEmpty
                  ? const EmptyState(compact: true, glyph: '棚', title: 'No shelves yet', message: 'Create one — “Best fights”, “Comfort reads”, anything.')
                  : ListView(shrinkWrap: true, children: [
                      for (final s in list)
                        CheckboxListTile(
                          value: inShelves.contains(s.id),
                          title: Text(s.name),
                          subtitle: Text('${s.items.length} manga · ${s.isPublic ? 'Public' : 'Private'}'),
                          onChanged: (on) async {
                            try {
                              final repo = ref.read(shelfRepoProvider);
                              if (on == true) {
                                await repo.add(s.id, manga);
                              } else {
                                await repo.remove(s.id, manga.id);
                              }
                              invalidateShelves(ref);
                            } catch (e) {
                              if (context.mounted) showError(context, e);
                            }
                          },
                        ),
                    ]),
            ),
          ),
          const SizedBox(height: Space.md),
        ]),
      ),
    );
  }
}

/// A reader's shelves (/shelves for yours, /u/:username/shelves for others).
class ShelvesScreen extends ConsumerWidget {
  const ShelvesScreen({super.key, this.username});
  final String? username;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(myProfileProvider);
    final isMe = username == null || username!.toLowerCase() == me?.username.toLowerCase();
    if (isMe && me == null) {
      return Scaffold(appBar: AppBar(leading: const BackOrHome()), body: const ListSkeleton());
    }
    final profile = isMe ? AsyncData(me!) : ref.watch(profileByUsernameProvider(username!));
    return Scaffold(
      appBar: AppBar(
        leading: const BackOrHome(),
        title: Text(isMe ? 'My shelves' : '@$username’s shelves'),
      ),
      floatingActionButton: isMe
          ? FloatingActionButton.extended(
              onPressed: () => showShelfEditor(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('New shelf'),
            )
          : null,
      body: profile.when(
        loading: () => const ListSkeleton(),
        error: (e, _) => ErrorState(error: e),
        data: (p) => ref.watch(shelvesForUserProvider(p.id)).when(
              loading: () => const ListSkeleton(count: 4, height: 140),
              error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(shelvesForUserProvider(p.id))),
              data: (list) => list.isEmpty
                  ? EmptyState(
                      glyph: '棚',
                      title: isMe ? 'Make your first shelf' : 'No public shelves',
                      message: isMe
                          ? 'Group manga your way — “Best fights”, “Comfort reads”, “Peak art”. Share them with a link.'
                          : '${p.name} hasn’t shared any shelves yet.',
                      actionLabel: isMe ? 'New shelf' : null,
                      onAction: isMe ? () => showShelfEditor(context, ref) : null,
                    )
                  : MaxWidth(
                      max: 900,
                      child: GridView.builder(
                        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, 96),
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 220,
                          mainAxisExtent: 230,
                          crossAxisSpacing: Space.md,
                          mainAxisSpacing: Space.md,
                        ),
                        itemCount: list.length,
                        itemBuilder: (_, i) => _ShelfTile(shelf: list[i]),
                      ),
                    ),
            ),
      ),
    );
  }
}

class _ShelfTile extends StatelessWidget {
  const _ShelfTile({required this.shelf});
  final Shelf shelf;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    return Panel(
      padding: const EdgeInsets.all(Space.md),
      onTap: () => context.push('/shelf/${shelf.id}'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Center(child: ShelfCoverStack(shelf: shelf)),
        const Spacer(),
        Text(shelf.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
        Row(children: [
          Text('${shelf.items.length} manga', style: context.text.labelSmall),
          if (!shelf.isPublic) ...[const SizedBox(width: 6), Icon(Icons.lock_outline, size: 12, color: c.inkFaint)],
        ]),
      ]),
    );
  }
}

/// One shelf: covers, description, reorder/remove for the owner, share.
class ShelfScreen extends ConsumerWidget {
  const ShelfScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shelf = ref.watch(shelfProvider(id));
    final uid = ref.watch(uidProvider);
    return shelf.when(
      loading: () => Scaffold(appBar: AppBar(leading: const BackOrHome()), body: const CoverGridSkeleton()),
      error: (e, _) => Scaffold(appBar: AppBar(leading: const BackOrHome()), body: ErrorState(error: e, onRetry: () => ref.invalidate(shelfProvider(id)))),
      data: (s) {
        final mine = s.userId == uid;
        return Scaffold(
          appBar: AppBar(
            leading: const BackOrHome(),
            title: Text(s.name),
            actions: [
              if (s.isPublic)
                IconButton(
                  tooltip: 'Share shelf',
                  onPressed: () => shareText(context, '“${s.name}” — a manga shelf on ToonBound', '/shelf/${s.id}'),
                  icon: const Icon(Icons.ios_share_rounded, size: 20),
                ),
              if (mine)
                PopupMenuButton<String>(
                  onSelected: (v) async {
                    if (v == 'edit') {
                      await showShelfEditor(context, ref, shelf: s);
                    } else if (v == 'delete') {
                      if (!await confirm(context, title: 'Delete “${s.name}”?', message: 'The shelf is removed. The manga stay in your library.')) return;
                      try {
                        await ref.read(shelfRepoProvider).delete(s.id);
                        invalidateShelves(ref);
                        if (context.mounted) context.canPop() ? context.pop() : context.go('/library');
                      } catch (e) {
                        if (context.mounted) showError(context, e);
                      }
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit shelf')),
                    PopupMenuItem(value: 'delete', child: Text('Delete shelf')),
                  ],
                ),
            ],
          ),
          body: CustomScrollView(slivers: [
            SliverToBoxAdapter(
              child: MaxWidth(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.lg),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text('${s.items.length} manga', style: context.text.labelMedium),
                      if (s.ownerUsername != null) ...[
                        Text('  ·  by ', style: context.text.labelMedium),
                        InkWell(
                          onTap: () => Routes.user(context, s.ownerUsername!),
                          child: Text('@${s.ownerUsername}', style: context.text.labelMedium?.copyWith(color: context.mv.accent)),
                        ),
                      ],
                      if (!s.isPublic) ...[const SizedBox(width: 8), const Tag('Private', icon: Icons.lock_outline)],
                    ]),
                    if (s.description != null) ...[
                      const SizedBox(height: Space.sm),
                      Text(s.description!, style: context.text.bodyMedium),
                    ],
                  ]),
                ),
              ),
            ),
            if (s.items.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  glyph: '空',
                  title: 'Empty shelf',
                  message: mine ? 'Open any manga and tap “Add to shelf”.' : 'Nothing here yet.',
                  actionLabel: mine ? 'Find manga' : null,
                  onAction: mine ? () => context.go('/discover') : null,
                ),
              )
            else if (mine)
              SliverToBoxAdapter(child: MaxWidth(max: 760, child: _EditableShelfList(shelf: s)))
            else
              SliverMangaGrid(items: s.items, heroPrefix: 'shelf'),
            const SliverToBoxAdapter(child: SizedBox(height: Space.xxxl)),
          ]),
        );
      },
    );
  }
}

class _EditableShelfList extends ConsumerStatefulWidget {
  const _EditableShelfList({required this.shelf});
  final Shelf shelf;

  @override
  ConsumerState<_EditableShelfList> createState() => _EditableShelfListState();
}

class _EditableShelfListState extends ConsumerState<_EditableShelfList> {
  late List<Manga> _items = [...widget.shelf.items];

  @override
  void didUpdateWidget(covariant _EditableShelfList old) {
    super.didUpdateWidget(old);
    _items = [...widget.shelf.items];
  }

  @override
  Widget build(BuildContext context) {
    return ReorderableListView(
      shrinkWrap: true,
      buildDefaultDragHandles: false,
      physics: const NeverScrollableScrollPhysics(),
      onReorderItem: (a, b) async {
        setState(() => _items.insert(b, _items.removeAt(a)));
        try {
          await ref.read(shelfRepoProvider).reorder(widget.shelf.id, [for (final m in _items) m.id]);
        } catch (e) {
          if (context.mounted) showError(context, e);
        }
      },
      children: [
        for (final (i, m) in _items.indexed)
          MangaListTile(
            key: ValueKey(m.id),
            manga: m,
            heroPrefix: 'shelfl',
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                tooltip: 'Remove from shelf',
                icon: const Icon(Icons.close),
                onPressed: () async {
                  setState(() => _items.removeAt(i));
                  try {
                    await ref.read(shelfRepoProvider).remove(widget.shelf.id, m.id);
                    invalidateShelves(ref);
                  } catch (e) {
                    if (context.mounted) showError(context, e);
                  }
                },
              ),
              ReorderableDragStartListener(
                index: i,
                child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.drag_indicator_rounded)),
              ),
            ]),
          ),
      ],
    );
  }
}
