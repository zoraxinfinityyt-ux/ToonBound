import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/tokens.dart';
import '../../data/anilist/manga_query.dart';
import '../../data/models/manga.dart';
import '../../state/providers.dart';
import '../../widgets/community_widgets.dart';
import '../../widgets/manga_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/sheets.dart';
import '../../widgets/states.dart';
import '../auth/auth_screens.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final _p = ref.read(myProfileProvider)!;
  late final _display = TextEditingController(text: _p.displayName ?? '');
  late final _username = TextEditingController(text: _p.username);
  late final _bio = TextEditingController(text: _p.bio ?? '');
  late final _genres = {..._p.favoriteGenres};
  late bool _libraryPublic = _p.libraryPublic;
  List<Manga>? _favorites;
  String? _avatarUrl;
  bool _uploading = false;
  bool _saving = false;
  bool? _nameAvailable;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _avatarUrl = _p.avatarUrl;
    if (_p.favoriteManga.isNotEmpty) {
      ref.read(anilistProvider).byIds(_p.favoriteManga).then((list) {
        if (mounted) setState(() => _favorites = list);
      }).catchError((_) {
        if (mounted) setState(() => _favorites = []);
      });
    } else {
      _favorites = [];
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _display.dispose();
    _username.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 512, maxHeight: 512, imageQuality: 85);
    if (file == null) return;
    setState(() => _uploading = true);
    try {
      final bytes = await file.readAsBytes();
      final name = file.name.toLowerCase();
      final ext = name.contains('.') ? name.split('.').last : 'jpeg';
      final url = await ref.read(profileRepoProvider).uploadAvatar(bytes, ext);
      setState(() => _avatarUrl = url);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _checkName(String v) {
    _debounce?.cancel();
    if (v.toLowerCase() == _p.username.toLowerCase() || Validators.usernameRule(v) != null) {
      setState(() => _nameAvailable = null);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      try {
        final ok = await ref.read(authRepoProvider).usernameAvailable(v);
        if (mounted && _username.text == v) setState(() => _nameAvailable = ok);
      } catch (_) {}
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate() || _nameAvailable == false) return;
    setState(() => _saving = true);
    try {
      final updated = await ref.read(profileRepoProvider).update(
            username: _username.text.trim() == _p.username ? null : _username.text.trim(),
            displayName: _display.text.trim(),
            bio: _bio.text.trim(),
            avatarUrl: _avatarUrl,
            clearAvatar: _avatarUrl == null && _p.avatarUrl != null,
            favoriteGenres: _genres.toList(),
            favoriteManga: _favorites?.map((m) => m.id).toList(),
            libraryPublic: _libraryPublic,
          );
      ref.read(sessionProvider.notifier).setProfile(updated);
      ref.invalidate(profileByUsernameProvider);
      if (mounted) {
        showSnack(context, 'Profile saved');
        context.pop();
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final preview = _p;
    return Scaffold(
      appBar: AppBar(leading: const BackOrHome(), 
        title: const Text('Edit profile'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: Space.md),
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
              onPressed: _saving || _uploading ? null : _save,
              child: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save'),
            ),
          ),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(Space.gutter), children: [
          MaxWidth(
            max: 720,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(
                child: Stack(children: [
                  Avatar(
                    profile: preview.copyWithAvatar(_avatarUrl),
                    size: 104,
                    onTap: _uploading ? null : _pickAvatar,
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Material(
                      color: c.accent,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _uploading ? null : _pickAvatar,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: _uploading
                              ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: c.onAccent))
                              : Icon(Icons.photo_camera_outlined, size: 18, color: c.onAccent),
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
              if (_avatarUrl != null)
                Center(child: TextButton(onPressed: () => setState(() => _avatarUrl = null), child: const Text('Remove photo'))),
              const SizedBox(height: Space.xl),
              TextFormField(
                controller: _display,
                maxLength: 40,
                decoration: const InputDecoration(labelText: 'Display name'),
              ),
              const SizedBox(height: Space.md),
              TextFormField(
                controller: _username,
                maxLength: 20,
                onChanged: _checkName,
                validator: Validators.usernameRule,
                decoration: InputDecoration(
                  labelText: 'Username',
                  prefixText: '@',
                  errorText: _nameAvailable == false ? 'That username is taken' : null,
                  suffixIcon: _nameAvailable == true ? Icon(Icons.check_circle, color: c.success) : null,
                ),
              ),
              const SizedBox(height: Space.md),
              TextFormField(
                controller: _bio,
                maxLength: 300,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Bio', alignLabelWithHint: true, hintText: 'What kind of reader are you?'),
              ),
              const SizedBox(height: Space.lg),
              Text('Favorite genres', style: context.text.titleMedium),
              const SizedBox(height: Space.sm),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final g in Genres.all)
                  FilterChip(
                    label: Text(g.name),
                    selected: _genres.contains(g.name),
                    onSelected: (v) => setState(() {
                      if (v && _genres.length >= 12) return;
                      v ? _genres.add(g.name) : _genres.remove(g.name);
                    }),
                  ),
              ]),
              const SizedBox(height: Space.xl),
              Row(children: [
                Expanded(child: Text('Favorite manga (${_favorites?.length ?? 0}/12)', style: context.text.titleMedium)),
                TextButton.icon(
                  onPressed: (_favorites?.length ?? 12) >= 12
                      ? null
                      : () async {
                          final m = await showMangaPicker(context, title: 'Add a favorite', allowAnime: false);
                          if (m != null && !(_favorites!.any((x) => x.id == m.id))) setState(() => _favorites!.add(m));
                        },
                  icon: const Icon(Icons.add),
                  label: const Text('Add'),
                ),
              ]),
              const SizedBox(height: Space.sm),
              if (_favorites == null)
                const CoverRailSkeleton(itemWidth: 90)
              else if (_favorites!.isEmpty)
                Text('Showcase up to 12 manga on your profile.', style: context.text.bodySmall)
              else
                ReorderableListView(
                  shrinkWrap: true,
                  // Explicit handle: the default one overlapped the remove button on web/desktop.
                  buildDefaultDragHandles: false,
                  physics: const NeverScrollableScrollPhysics(),
                  onReorderItem: (a, b) => setState(() {
                    _favorites!.insert(b, _favorites!.removeAt(a));
                  }),
                  children: [
                    for (final (i, m) in _favorites!.indexed)
                      ListTile(
                        key: ValueKey(m.id),
                        contentPadding: EdgeInsets.zero,
                        leading: SizedBox(width: 36, child: MangaCover(manga: m, memWidth: 72)),
                        title: Text(m.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                            tooltip: 'Remove',
                            onPressed: () => setState(() => _favorites!.remove(m)),
                            icon: const Icon(Icons.close),
                          ),
                          ReorderableDragStartListener(
                            index: i,
                            child: Tooltip(
                              message: 'Drag to reorder',
                              child: MouseRegion(
                                cursor: SystemMouseCursors.grab,
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Icon(Icons.drag_indicator_rounded, color: c.inkFaint),
                                ),
                              ),
                            ),
                          ),
                        ]),
                      ),
                  ],
                ),
              const SizedBox(height: Space.xl),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _libraryPublic,
                onChanged: (v) => setState(() => _libraryPublic = v),
                title: const Text('Public library'),
                subtitle: Text('Let other readers browse your collection.', style: context.text.bodySmall),
              ),
              const SizedBox(height: Space.xxl),
            ]),
          ),
        ]),
      ),
    );
  }
}
