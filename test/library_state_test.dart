import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangaverse/data/models/manga.dart';
import 'package:mangaverse/data/models/social.dart';
import 'package:mangaverse/data/repositories/library_repository.dart';
import 'package:mangaverse/state/providers.dart';

/// Initial fetch is slow and returns the server state *as of when it started*
/// (empty), while writes complete quickly — the exact race seen right after login.
class _SlowFetchRepo extends LibraryRepository {
  _SlowFetchRepo() : super(MangaCacheRepository());
  final writes = <int, LibraryStatus>{};

  @override
  Future<List<LibraryEntry>> forUser(String userId) async {
    final snapshot = Map.of(writes);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final now = DateTime.now();
    return [
      for (final e in snapshot.entries)
        LibraryEntry(manga: Manga(id: e.key, title: 'm${e.key}'), status: e.value, createdAt: now, updatedAt: now),
    ];
  }

  @override
  Future<void> setStatus(Manga manga, LibraryStatus status) async => writes[manga.id] = status;

  @override
  Future<void> remove(int mangaId) async => writes.remove(mangaId);
}

void main() {
  test('library writes issued while the initial load is in flight are not lost', () async {
    final repo = _SlowFetchRepo();
    final c = ProviderContainer(overrides: [
      uidProvider.overrideWithValue('user-1'),
      libraryRepoProvider.overrideWithValue(repo),
    ]);
    addTearDown(c.dispose);
    c.listen(libraryProvider, (_, _) {});

    final lib = c.read(libraryProvider.notifier);
    await Future.wait([
      lib.setStatus(const Manga(id: 1, title: 'Berserk'), LibraryStatus.completed),
      lib.setStatus(const Manga(id: 2, title: 'Vinland Saga'), LibraryStatus.reading),
      lib.setStatus(const Manga(id: 3, title: 'Chainsaw Man'), LibraryStatus.reading),
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 300));

    final ids = c.read(libraryProvider).value!.map((e) => e.manga.id).toSet();
    expect(ids, {1, 2, 3});
    expect(c.read(libraryEntryProvider(1))?.status, LibraryStatus.completed);

    await lib.remove(2);
    expect(c.read(libraryProvider).value!.map((e) => e.manga.id).toSet(), {1, 3});
  });
}
