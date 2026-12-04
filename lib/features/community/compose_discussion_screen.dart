import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/tokens.dart';
import '../../data/models/manga.dart';
import '../../data/models/social.dart';
import '../../data/repositories/community_repository.dart';
import '../../state/providers.dart';
import '../../widgets/manga_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/rich_post_text.dart';
import '../../widgets/sheets.dart';
import '../../widgets/states.dart';
import 'discussion_screen.dart';

class ComposeDiscussionScreen extends ConsumerStatefulWidget {
  const ComposeDiscussionScreen({super.key, this.manga, this.editId, this.fanArt = false});
  final Manga? manga;
  final String? editId;

  /// Post fan art: images required, short title, optional caption, artist credit.
  final bool fanArt;

  @override
  ConsumerState<ComposeDiscussionScreen> createState() => _ComposeDiscussionScreenState();
}

class _ComposeDiscussionScreenState extends ConsumerState<ComposeDiscussionScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _tag = TextEditingController();
  final _tagFocus = FocusNode();
  final _bodyFocus = FocusNode();
  final _images = <String>[];
  final _originalImages = <String>{};
  final _uploadedNow = <String>{};
  final _removedOriginal = <String>[];
  bool _uploading = false;
  final _tags = <String>[];
  late DiscussionCategory _category = widget.fanArt
      ? DiscussionCategory.fanArt
      : widget.manga != null
          ? DiscussionCategory.mangaSpecific
          : DiscussionCategory.general;
  bool get _isArt => _category == DiscussionCategory.fanArt;
  final _credit = TextEditingController();
  bool _ownArt = true;
  Manga? _manga;
  bool _spoiler = false;
  bool _busy = false;
  bool _loading = false;
  bool _dirty = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _manga = widget.manga;
    if (widget.editId != null) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final d = await ref.read(discussionRepoProvider).get(widget.editId!);
      if (d.userId != ref.read(uidProvider)) throw Exception('not owner');
      setState(() {
        _title.text = d.title;
        _body.text = d.body;
        _tags.addAll(d.tags);
        _category = d.category;
        _manga = d.manga;
        _spoiler = d.spoiler;
        _images.addAll(d.imageUrls);
        _originalImages.addAll(d.imageUrls);
        _credit.text = d.artCredit ?? '';
        _ownArt = d.artCredit == null;
      });
    } catch (_) {
      setState(() => _error = 'This discussion could not be loaded for editing.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _credit.dispose();
    _tag.dispose();
    _tagFocus.dispose();
    _bodyFocus.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    final room = DiscussionRepository.maxImages - _images.length;
    if (room <= 0) return;
    final files = await ImagePicker().pickMultiImage(maxWidth: 2048, maxHeight: 2048, imageQuality: 85, limit: room > 1 ? room : null);
    if (files.isEmpty || !mounted) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    final repo = ref.read(discussionRepoProvider);
    try {
      for (final f in files.take(room)) {
        final source = f.name.contains('.') ? f.name : (f.mimeType ?? 'image/jpeg');
        final ext = source.split(RegExp(r'[./]')).last;
        final url = await repo.uploadPostImage(await f.readAsBytes(), ext);
        if (!mounted) return;
        setState(() {
          _images.add(url);
          _uploadedNow.add(url);
          _dirty = true;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _removeImage(String url) {
    setState(() {
      _images.remove(url);
      _dirty = true;
    });
    if (_originalImages.contains(url)) {
      _removedOriginal.add(url); // removed from Storage only once the edit is saved
    } else {
      _uploadedNow.remove(url);
      ref.read(discussionRepoProvider).discardImages([url]);
    }
  }

  /// Draft abandoned: drop images uploaded in this session that never got attached.
  void _discardUploads() {
    if (_uploadedNow.isEmpty) return;
    ref.read(discussionRepoProvider).discardImages(_uploadedNow.toList());
    _uploadedNow.clear();
  }

  void _addTag() {
    final t = _tag.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9\-]'), '');
    if (t.length < 2 || t.length > 24 || _tags.contains(t) || _tags.length >= 5) {
      _tag.clear();
      return;
    }
    setState(() {
      _tags.add(t);
      _dirty = true;
    });
    _tag.clear();
    // Keep typing: re-focus the field after the chip row grows.
    if (_tags.length < 5) WidgetsBinding.instance.addPostFrameCallback((_) => _tagFocus.requestFocus());
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    if (_uploading) return;
    if (_isArt && _images.isEmpty) {
      setState(() => _error = 'Add at least one image of your art.');
      return;
    }
    setState(() => _busy = true);
    try {
      final repo = ref.read(discussionRepoProvider);
      final Discussion d;
      if (widget.editId != null) {
        d = await repo.update(widget.editId!,
            title: _title.text,
            body: _body.text,
            category: _category,
            tags: _tags,
            spoiler: _spoiler,
            manga: _manga,
            imageUrls: _images,
            removedImageUrls: _removedOriginal,
            artCredit: _ownArt ? null : _credit.text);
        ref.invalidate(discussionProvider(d.id));
      } else {
        d = await repo.create(
            title: _title.text,
            body: _body.text,
            category: _category,
            tags: _tags,
            spoiler: _spoiler,
            manga: _manga,
            imageUrls: _images,
            artCredit: _ownArt ? null : _credit.text);
      }
      _uploadedNow.clear();
      invalidateDiscussionCaches(ref);
      _dirty = false;
      if (!mounted) return;
      showSnack(
          context,
          switch (d.artStatus) {
            'blocked' => 'Your art was removed: explicit content isn\'t allowed',
            'review' || 'checking' => 'Saved. A moderator will review your art shortly',
            'approved' => 'Your fan art is live!',
            _ => widget.editId != null ? 'Discussion updated' : 'Discussion published',
          });
      if (widget.editId != null) {
        context.pop();
      } else {
        context.pushReplacement('/discussion/${d.id}');
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final editing = widget.editId != null;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await confirm(context, title: 'Discard post?', message: 'Your draft will be lost.', action: 'Discard') && context.mounted) {
          _discardUploads();
          setState(() => _dirty = false);
          context.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(leading: const BackOrHome(), 
          title: Text(_isArt ? (editing ? 'Edit fan art' : 'Post fan art') : (editing ? 'Edit discussion' : 'New discussion')),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: Space.md),
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                onPressed: _busy || _loading || _uploading ? null : _submit,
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
                    max: 760,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: Space.lg),
                          child: Panel(borderColor: c.danger, child: Text(_error!, style: context.text.bodySmall?.copyWith(color: c.ink))),
                        ),
                      if (_isArt)
                        Padding(
                          padding: const EdgeInsets.only(bottom: Space.lg),
                          child: Text(
                            'Share art of your favorite manga and anime. Suggestive art is fine; nudity and sexual content are removed automatically.',
                            style: context.text.bodySmall,
                          ),
                        )
                      else ...[
                      Text('Category', style: context.text.titleSmall),
                      const SizedBox(height: Space.sm),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        for (final cat in DiscussionCategory.values.where((c) => c != DiscussionCategory.fanArt))
                          ChoiceChip(
                            avatar: Icon(cat.icon, size: 15),
                            label: Text(cat.label),
                            selected: _category == cat,
                            onSelected: (_) => setState(() {
                              _category = cat;
                              _dirty = true;
                            }),
                          ),
                      ]),
                      const SizedBox(height: Space.xl),
                      ],
                      TextFormField(
                        controller: _title,
                        maxLength: 150,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(labelText: 'Title', hintText: _isArt ? 'Name your piece' : 'Ask a question or make your case'),
                        validator: (v) => (v == null || v.trim().length < (_isArt ? 1 : 5))
                            ? (_isArt ? 'Give your art a title' : 'Titles need at least 5 characters')
                            : null,
                      ),
                      const SizedBox(height: Space.md),
                      FormattingToolbar(controller: _body, focusNode: _bodyFocus),
                      TextFormField(
                        controller: _body,
                        focusNode: _bodyFocus,
                        maxLength: 10000,
                        minLines: _isArt ? 3 : 8,
                        maxLines: 24,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                            labelText: _isArt ? 'Caption (optional)' : 'Body',
                            alignLabelWithHint: true,
                            hintText: _isArt ? 'Tools, process, the scene that inspired it…' : 'Share your thoughts, theory or recommendation…'),
                        validator: (v) => !_isArt && (v == null || v.trim().length < 10) ? 'Write at least 10 characters' : null,
                      ),
                      const SizedBox(height: Space.md),
                      Text('Images (up to ${DiscussionRepository.maxImages})', style: context.text.titleSmall),
                      const SizedBox(height: Space.sm),
                      Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
                        for (final url in _images)
                          Stack(children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(url,
                                  width: 96,
                                  height: 96,
                                  fit: BoxFit.cover,
                                  semanticLabel: 'Attached image',
                                  errorBuilder: (_, _, _) => Container(
                                      width: 96, height: 96, color: c.surfaceHigh, child: Icon(Icons.broken_image_outlined, color: c.inkFaint))),
                            ),
                            Positioned(
                              top: 2,
                              right: 2,
                              child: IconButton.filledTonal(
                                tooltip: 'Remove image',
                                iconSize: 16,
                                onPressed: _busy ? null : () => _removeImage(url),
                                icon: const Icon(Icons.close),
                              ),
                            ),
                          ]),
                        if (_images.length < DiscussionRepository.maxImages)
                          Semantics(
                            button: true,
                            label: 'Add images',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: _uploading || _busy ? null : _pickImages,
                              child: Container(
                                width: 96,
                                height: 96,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: c.line),
                                ),
                                child: Center(
                                  child: _uploading
                                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                                      : Icon(Icons.add_photo_alternate_outlined, color: c.accent),
                                ),
                              ),
                            ),
                          ),
                      ]),
                      const SizedBox(height: 4),
                      Text('JPEG, PNG, WebP or GIF, up to 5 MB each.', style: context.text.bodySmall?.copyWith(color: c.inkFaint)),
                      if (_isArt) ...[
                        const SizedBox(height: Space.lg),
                        Text('Who made it?', style: context.text.titleSmall),
                        const SizedBox(height: Space.sm),
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          ChoiceChip(label: const Text('I made this'), selected: _ownArt, onSelected: (_) => setState(() => _ownArt = true)),
                          ChoiceChip(label: const Text('Someone else (credit the artist)'), selected: !_ownArt, onSelected: (_) => setState(() => _ownArt = false)),
                        ]),
                        const SizedBox(height: Space.sm),
                        if (!_ownArt)
                          TextFormField(
                            controller: _credit,
                            maxLength: 200,
                            decoration: const InputDecoration(labelText: 'Artist name and link', hintText: 'e.g. @artist on Pixiv – pixiv.net/…'),
                            validator: (v) => !_ownArt && (v == null || v.trim().length < 2) ? 'Credit the artist' : null,
                          ),
                      ],
                      const SizedBox(height: Space.xl),
                      Text(_isArt ? 'Which manga or anime is it from?' : 'Attach a manga (optional)', style: context.text.titleSmall),
                      const SizedBox(height: Space.sm),
                      Panel(
                        padding: const EdgeInsets.all(10),
                        onTap: () async {
                          final m = await showMangaPicker(context, title: 'Attach a manga or anime');
                          if (m != null) {
                            setState(() {
                              _manga = m;
                              _dirty = true;
                            });
                          }
                        },
                        child: Row(children: [
                          if (_manga != null) ...[
                            SizedBox(width: 40, child: MangaCover(manga: _manga!, memWidth: 80)),
                            const SizedBox(width: Space.md),
                            Expanded(child: Text(_manga!.displayTitle, style: context.text.titleSmall)),
                            IconButton(
                              tooltip: 'Remove manga',
                              onPressed: () => setState(() {
                                _manga = null;
                                _dirty = true;
                              }),
                              icon: const Icon(Icons.close),
                            ),
                          ] else ...[
                            Icon(Icons.add_link_rounded, color: c.accent),
                            const SizedBox(width: Space.md),
                            Text('Link a manga', style: context.text.titleSmall),
                          ],
                        ]),
                      ),
                      const SizedBox(height: Space.xl),
                      Text('Tags (up to 5)', style: context.text.titleSmall),
                      const SizedBox(height: Space.sm),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        for (final t in _tags)
                          InputChip(label: Text('#$t'), onDeleted: () => setState(() {
                                _tags.remove(t);
                                _dirty = true;
                              })),
                      ]),
                      if (_tags.length < 5)
                        TextField(
                          controller: _tag,
                          focusNode: _tagFocus,
                          textInputAction: TextInputAction.done,
                          decoration: InputDecoration(
                            hintText: 'Add a tag and press enter',
                            prefixText: '# ',
                            suffixIcon: IconButton(tooltip: 'Add tag', onPressed: _addTag, icon: const Icon(Icons.add)),
                          ),
                          onSubmitted: (_) => _addTag(),
                        ),
                      const SizedBox(height: Space.md),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _spoiler,
                        onChanged: (v) => setState(() {
                          _spoiler = v;
                          _dirty = true;
                        }),
                        title: const Text('Contains spoilers'),
                        subtitle: Text('The preview is hidden and readers tap to reveal.', style: context.text.bodySmall),
                      ),
                    ]),
                  ),
                ]),
              ),
      ),
    );
  }
}
