import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/manga.dart';
import '../../data/models/social.dart';
import '../../data/repositories/community_repository.dart';
import '../../state/providers.dart';
import '../../widgets/community_widgets.dart';
import '../../widgets/manga_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/rich_post_text.dart';
import '../../widgets/sheets.dart';
import '../../widgets/states.dart';

void invalidateReviewCaches(WidgetRef ref, int mangaId) {
  ref.invalidate(reviewsFeedProvider);
  ref.invalidate(myReviewProvider(mangaId));
  ref.invalidate(myRatingProvider(mangaId));
  ref.invalidate(ratingStatsProvider(mangaId));
  ref.invalidate(recentReviewsProvider);
  ref.invalidate(libraryProvider);
  final uid = ref.read(uidProvider);
  if (uid != null) ref.invalidate(profileStatsProvider(uid));
}

class ComposeReviewScreen extends ConsumerStatefulWidget {
  const ComposeReviewScreen({super.key, this.manga, this.editId});
  final Manga? manga;
  final String? editId;

  @override
  ConsumerState<ComposeReviewScreen> createState() => _ComposeReviewScreenState();
}

class _ComposeReviewScreenState extends ConsumerState<ComposeReviewScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _bodyFocus = FocusNode();
  Manga? _manga;
  int? _rating;
  bool _spoiler = false;
  bool _busy = false;
  bool _dirty = false;
  bool _loading = false;
  String? _editId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _manga = widget.manga;
    _editId = widget.editId;
    if (_editId != null) {
      _loadExisting(_editId!);
    } else if (_manga != null) {
      _checkExisting(_manga!);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _bodyFocus.dispose();
    super.dispose();
  }

  void _fill(Review r) {
    _editId = r.id;
    _title.text = r.title;
    _body.text = r.body;
    _rating = r.rating;
    _spoiler = r.spoiler;
    _manga ??= r.manga;
  }

  Future<void> _loadExisting(String id) async {
    setState(() => _loading = true);
    try {
      final r = await ref.read(reviewRepoProvider).get(id);
      if (r.userId != ref.read(uidProvider)) throw Exception('not yours');
      if (mounted) setState(() => _fill(r));
    } catch (e) {
      if (mounted) setState(() => _error = 'This review could not be loaded for editing.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _checkExisting(Manga m) async {
    try {
      final r = await ref.read(reviewRepoProvider).mineFor(m.id);
      if (r != null && mounted) {
        setState(() => _fill(r));
        showSnack(context, "You've reviewed this before — editing your existing review.");
      } else {
        final existingRating = await ref.read(ratingRepoProvider).mine(m.id);
        if (mounted && existingRating != null && _rating == null) setState(() => _rating = existingRating);
      }
    } catch (_) {}
  }

  Future<void> _pickManga() async {
    final m = await showMangaPicker(context, title: 'Which manga are you reviewing?');
    if (m == null) return;
    setState(() {
      _manga = m;
      _dirty = true;
    });
    _checkExisting(m);
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (_manga == null) return setState(() => _error = 'Choose the manga you are reviewing.');
    if (_rating == null) return setState(() => _error = 'Give the manga a rating from 1 to 10.');
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final repo = ref.read(reviewRepoProvider);
      final Review saved;
      if (_editId != null) {
        saved = await repo.update(_editId!, rating: _rating!, title: _title.text, body: _body.text, spoiler: _spoiler);
      } else {
        saved = await repo.create(manga: _manga!, rating: _rating!, title: _title.text, body: _body.text, spoiler: _spoiler);
      }
      invalidateReviewCaches(ref, _manga!.id);
      _dirty = false;
      if (!mounted) return;
      showSnack(context, widget.editId != null ? 'Review updated' : 'Review published');
      if (widget.editId != null) {
        context.pop();
      } else {
        context.pushReplacement('/review/${saved.id}');
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    if (_editId == null) return;
    if (!await confirm(context, title: 'Delete review?', message: 'This permanently removes your review and its likes. Your rating stays.')) return;
    try {
      await ref.read(reviewRepoProvider).delete(_editId!);
      if (_manga != null) invalidateReviewCaches(ref, _manga!.id);
      _dirty = false;
      if (mounted) {
        showSnack(context, 'Review deleted');
        context.pop();
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final editing = _editId != null;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await confirm(context, title: 'Discard review?', message: 'Your changes will be lost.', action: 'Discard') && context.mounted) {
          setState(() => _dirty = false);
          context.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(leading: const BackOrHome(), 
          title: Text(editing ? 'Edit review' : 'Write a review'),
          actions: [
            if (editing) IconButton(tooltip: 'Delete', onPressed: _delete, icon: Icon(Icons.delete_outline, color: c.danger)),
            Padding(
              padding: const EdgeInsets.only(right: Space.md),
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                onPressed: _busy || _loading ? null : _submit,
                child: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(editing ? 'Save' : 'Publish'),
              ),
            ),
          ],
        ),
        body: _loading
            ? const ListSkeleton(count: 3)
            : Form(
                key: _form,
                onChanged: () => _dirty = true,
                child: ListView(padding: const EdgeInsets.all(Space.gutter), children: [
                  MaxWidth(
                    max: 720,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: Space.lg),
                          child: Panel(borderColor: c.danger, child: Text(_error!, style: context.text.bodySmall?.copyWith(color: c.ink))),
                        ),
                      Panel(
                        onTap: editing ? null : _pickManga,
                        child: _manga == null
                            ? Row(children: [
                                Icon(Icons.add_circle_outline, color: c.accent),
                                const SizedBox(width: Space.md),
                                Text('Choose a manga to review', style: context.text.titleMedium),
                              ])
                            : Row(children: [
                                SizedBox(width: 52, child: MangaCover(manga: _manga!, memWidth: 100)),
                                const SizedBox(width: Space.md),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text('REVIEWING', style: MvType.kicker(c.accent)),
                                    Text(_manga!.displayTitle, style: context.text.titleMedium),
                                  ]),
                                ),
                                if (!editing) TextButton(onPressed: _pickManga, child: const Text('Change')),
                              ]),
                      ),
                      const SizedBox(height: Space.xl),
                      Text('Your rating', style: context.text.titleMedium),
                      const SizedBox(height: Space.md),
                      RatingMeter(value: _rating, onChanged: (v) => setState(() {
                            _rating = v;
                            _dirty = true;
                          })),
                      const SizedBox(height: Space.xl),
                      TextFormField(
                        controller: _title,
                        maxLength: 120,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(labelText: 'Headline', hintText: 'Sum up your take in a line'),
                        validator: (v) => (v == null || v.trim().length < 3) ? 'Add a headline (3+ characters)' : null,
                      ),
                      const SizedBox(height: Space.md),
                      FormattingToolbar(controller: _body, focusNode: _bodyFocus),
                      TextFormField(
                        controller: _body,
                        focusNode: _bodyFocus,
                        maxLength: 8000,
                        minLines: 8,
                        maxLines: 20,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Review',
                          alignLabelWithHint: true,
                          hintText: 'What worked, what didn\'t, who should read it…',
                        ),
                        validator: (v) {
                          final n = v?.trim().length ?? 0;
                          if (n < 30) return 'Write at least 30 characters (${30 - n} to go)';
                          return null;
                        },
                      ),
                      const SizedBox(height: Space.sm),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _spoiler,
                        onChanged: (v) => setState(() {
                          _spoiler = v;
                          _dirty = true;
                        }),
                        title: const Text('Contains spoilers'),
                        subtitle: Text('Readers will see a warning and must tap to reveal.', style: context.text.bodySmall),
                      ),
                    ]),
                  ),
                ]),
              ),
      ),
    );
  }
}

class ReviewDetailScreen extends ConsumerWidget {
  const ReviewDetailScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final review = ref.watch(reviewProvider(id));
    return Scaffold(
      appBar: AppBar(leading: const BackOrHome(), title: const Text('Review')),
      body: review.when(
        loading: () => const ListSkeleton(count: 1, height: 320),
        error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(reviewProvider(id))),
        data: (r) => ListView(padding: const EdgeInsets.all(Space.gutter), children: [
          MaxWidth(
            max: 760,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (r.manga != null) ...[
                MangaListTile(manga: r.manga!, heroPrefix: 'rv'),
                const SizedBox(height: Space.md),
              ],
              ReviewCard(
                review: r,
                expanded: true,
                onDeleted: () {
                  invalidateReviewCaches(ref, r.mangaId);
                  if (context.mounted) context.pop();
                },
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// All reviews for one manga, sortable and paginated.
class MangaReviewsScreen extends ConsumerStatefulWidget {
  const MangaReviewsScreen({super.key, required this.mangaId, this.manga});
  final int mangaId;
  final Manga? manga;

  @override
  ConsumerState<MangaReviewsScreen> createState() => _MangaReviewsScreenState();
}

class _MangaReviewsScreenState extends ConsumerState<MangaReviewsScreen> {
  ReviewSort _sort = ReviewSort.helpful;

  @override
  Widget build(BuildContext context) {
    final args = (mangaId: widget.mangaId, userId: null, sort: _sort);
    return Scaffold(
      appBar: AppBar(leading: const BackOrHome(), 
        title: Text(widget.manga == null ? 'Reviews' : 'Reviews · ${widget.manga!.displayTitle}', overflow: TextOverflow.ellipsis),
        actions: [
          PopupMenuButton<ReviewSort>(
            tooltip: 'Sort reviews',
            icon: const Icon(Icons.swap_vert_rounded),
            initialValue: _sort,
            onSelected: (s) => setState(() => _sort = s),
            itemBuilder: (_) => [for (final s in ReviewSort.values) PopupMenuItem(value: s, child: Text(s.label))],
          ),
        ],
      ),
      body: ReviewFeedList(args: args, showManga: false),
    );
  }
}

/// Paginated review list with states. Reused on profiles.
class ReviewFeedList extends ConsumerWidget {
  const ReviewFeedList({super.key, required this.args, this.showManga = true, this.emptyTitle = 'No reviews yet', this.emptyMessage = 'Reviews will appear here.'});
  final ReviewFeedArgs args;
  final bool showManga;
  final String emptyTitle;
  final String emptyMessage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(reviewsFeedProvider(args));
    final n = ref.read(reviewsFeedProvider(args).notifier);
    if (feed.isInitialLoading) return const ListSkeleton(count: 3, height: 170);
    if (feed.error != null && feed.items.isEmpty) return ErrorState(error: feed.error!, onRetry: n.refresh);
    if (feed.isEmpty) return EmptyState(glyph: '評', title: emptyTitle, message: emptyMessage);
    return RefreshIndicator(
      onRefresh: n.refresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: (s) {
          if (s.metrics.pixels > s.metrics.maxScrollExtent - 500) n.loadMore();
          return false;
        },
        child: ListView.separated(
          padding: const EdgeInsets.all(Space.gutter),
          itemCount: feed.items.length + 1,
          separatorBuilder: (_, _) => const SizedBox(height: Space.md),
          itemBuilder: (_, i) {
            if (i == feed.items.length) {
              if (feed.loading) return const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()));
              if (feed.error != null) return InlineError(error: feed.error!, onRetry: n.loadMore);
              return const SizedBox(height: Space.xl);
            }
            final r = feed.items[i];
            return MaxWidth(
              max: 760,
              child: ReviewCard(review: r, showManga: showManga, onDeleted: () => n.removeWhere((x) => x.id == r.id)),
            );
          },
        ),
      ),
    );
  }
}
