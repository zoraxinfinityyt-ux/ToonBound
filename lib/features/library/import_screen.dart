import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/importer.dart';
import '../../data/models/social.dart';
import '../../state/providers.dart';
import '../../state/recommendations.dart';
import '../../widgets/primitives.dart';
import '../../widgets/states.dart';

final importerProvider = Provider(
  (ref) => Importer(ref.watch(anilistProvider), ref.watch(libraryRepoProvider), ref.watch(ratingRepoProvider)),
);

enum _Source { anilist, mal }

class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key});

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  final _user = TextEditingController();
  _Source _source = _Source.anilist;
  ImportPlan? _plan;
  String? _sourceLabel;
  bool _busy = false;
  String? _error;
  bool _includeScores = true;
  bool _overwrite = false;
  int? _done;

  @override
  void dispose() {
    _user.dispose();
    super.dispose();
  }

  Future<void> _preview(Future<ImportPlan> Function() build, String label) async {
    setState(() {
      _busy = true;
      _error = null;
      _plan = null;
      _done = null;
    });
    try {
      final plan = await build();
      if (mounted) {
        setState(() {
          _plan = plan;
          _sourceLabel = label;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickMal() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['xml', 'gz']);
    if (files.isEmpty) return;
    final f = files.first;
    final bytes = await f.readAsBytes();
    await _preview(() => ref.read(importerProvider).planFromMalExport(bytes), f.name);
  }

  Future<void> _run() async {
    final plan = _plan;
    if (plan == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final n = await ref.read(importerProvider).run(plan, includeScores: _includeScores, overwrite: _overwrite);
      await ref.read(libraryProvider.notifier).reload();
      ref.invalidate(recommendationsProvider);
      ref.invalidate(libraryUpdatesProvider);
      final uid = ref.read(uidProvider);
      if (uid != null) ref.invalidate(profileStatsProvider(uid));
      if (mounted) setState(() => _done = n);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    return Scaffold(
      appBar: AppBar(leading: const BackOrHome(), title: const Text('Import your list')),
      body: ListView(padding: const EdgeInsets.all(Space.gutter), children: [
        MaxWidth(
          max: 680,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Kicker('Import', jp: '移行'),
            const SizedBox(height: Space.sm),
            Text('BRING YOUR SHELF', style: MvType.display(c.ink, size: 34)),
            Text('Move your manga list from AniList or MyAnimeList into ToonBound — statuses, chapter progress and scores.',
                style: context.text.bodyMedium?.copyWith(color: c.inkMuted)),
            const SizedBox(height: Space.xl),
            SegmentedButton<_Source>(
              segments: const [
                ButtonSegment(value: _Source.anilist, label: Text('AniList')),
                ButtonSegment(value: _Source.mal, label: Text('MyAnimeList')),
              ],
              selected: {_source},
              onSelectionChanged: (s) => setState(() {
                _source = s.first;
                _plan = null;
                _error = null;
                _done = null;
              }),
            ),
            const SizedBox(height: Space.lg),
            if (_source == _Source.anilist) ...[
              Text('Your AniList manga list must be public.', style: context.text.bodySmall),
              const SizedBox(height: Space.sm),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _user,
                    textInputAction: TextInputAction.go,
                    autocorrect: false,
                    decoration: const InputDecoration(labelText: 'AniList username', prefixIcon: Icon(Icons.person_search_outlined)),
                    onSubmitted: (_) => _preview(() => ref.read(importerProvider).planFromAniList(_user.text), 'AniList · ${_user.text.trim()}'),
                  ),
                ),
                const SizedBox(width: Space.sm),
                FilledButton(
                  onPressed: _busy ? null : () => _preview(() => ref.read(importerProvider).planFromAniList(_user.text), 'AniList · ${_user.text.trim()}'),
                  child: const Text('Preview'),
                ),
              ]),
            ] else ...[
              Panel(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('How to get your MyAnimeList file', style: context.text.titleSmall),
                  const SizedBox(height: Space.sm),
                  for (final s in const [
                    '1. On myanimelist.net, open your profile menu → Account Settings → Export Lists (or go to myanimelist.net/panel.php?go=export).',
                    '2. Choose “Export My Manga List” and download the file (.xml.gz).',
                    '3. Pick that file below — no need to unzip it.',
                  ])
                    Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(s, style: context.text.bodySmall?.copyWith(color: c.ink))),
                ]),
              ),
              const SizedBox(height: Space.md),
              OutlinedButton.icon(
                onPressed: _busy ? null : _pickMal,
                icon: const Icon(Icons.upload_file_outlined),
                label: const Text('Choose export file'),
              ),
            ],
            const SizedBox(height: Space.lg),
            if (_busy && _plan == null) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
            if (_error != null) Panel(borderColor: c.danger, child: Text(_error!, style: context.text.bodySmall?.copyWith(color: c.ink))),
            if (_done != null)
              EmptyState(
                compact: true,
                glyph: '完',
                title: 'Import complete',
                message: _overwrite
                    ? '$_done manga imported or updated on your shelf.'
                    : '$_done new manga added. Titles already on your shelf were left as they were.',
                actionLabel: 'Open my library',
                onAction: () => context.go('/library'),
              )
            else if (_plan != null)
              _PlanPreview(
                plan: _plan!,
                source: _sourceLabel ?? '',
                includeScores: _includeScores,
                overwrite: _overwrite,
                busy: _busy,
                onScores: (v) => setState(() => _includeScores = v),
                onOverwrite: (v) => setState(() => _overwrite = v),
                onImport: _run,
              ),
          ]),
        ),
      ]),
    );
  }
}

class _PlanPreview extends StatelessWidget {
  const _PlanPreview({
    required this.plan,
    required this.source,
    required this.includeScores,
    required this.overwrite,
    required this.busy,
    required this.onScores,
    required this.onOverwrite,
    required this.onImport,
  });
  final ImportPlan plan;
  final String source;
  final bool includeScores;
  final bool overwrite;
  final bool busy;
  final ValueChanged<bool> onScores;
  final ValueChanged<bool> onOverwrite;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final counts = plan.countsByStatus;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(source, style: context.text.labelMedium),
        const SizedBox(height: 4),
        Text('${plan.items.length} manga ready to import', style: context.text.titleLarge),
        const SizedBox(height: Space.md),
        Wrap(spacing: Space.lg, runSpacing: Space.sm, children: [
          for (final s in LibraryStatus.values)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(s.icon, size: 16, color: s.color(c)),
              const SizedBox(width: 4),
              Text('${s.label} ${counts[s]}', style: context.text.labelMedium?.copyWith(color: c.ink)),
            ]),
        ]),
        if (plan.unmatched.isNotEmpty) ...[
          const SizedBox(height: Space.md),
          Text(
            '${plan.unmatched.length} title${plan.unmatched.length == 1 ? '' : 's'} couldn’t be matched and will be skipped: '
            '${plan.unmatched.take(5).join(', ')}${plan.unmatched.length > 5 ? '…' : ''}',
            style: context.text.bodySmall,
          ),
        ],
        const Divider(height: Space.xl),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: includeScores,
          onChanged: plan.scored == 0 ? null : onScores,
          title: Text('Import my scores (${plan.scored})'),
          subtitle: Text('Scores become your ToonBound ratings (1–10).', style: context.text.bodySmall),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: overwrite,
          onChanged: onOverwrite,
          title: const Text('Overwrite titles already on my shelf'),
          subtitle: Text('Off: keep your current ToonBound status and rating for those.', style: context.text.bodySmall),
        ),
        const SizedBox(height: Space.md),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: busy ? null : onImport,
            child: busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Text('Import ${plan.items.length} manga'),
          ),
        ),
      ]),
    );
  }
}
