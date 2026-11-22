import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../core/errors.dart';
import 'anilist/anilist_service.dart';
import 'models/social.dart';
import 'repositories/library_repository.dart';

/// Maps AniList (CURRENT, PLANNING, …) and MyAnimeList (Reading, Plan to Read, …)
/// statuses onto ToonBound's four shelves. Paused / on-hold titles go to
/// Reading, since the reader hasn't abandoned them.
LibraryStatus mapImportStatus(String source) {
  switch (source.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '')) {
    case 'current':
    case 'reading':
    case 'repeating':
    case 'rereading':
    case 'paused':
    case 'onhold':
      return LibraryStatus.reading;
    case 'completed':
      return LibraryStatus.completed;
    case 'dropped':
      return LibraryStatus.dropped;
    default:
      return LibraryStatus.wantToRead; // planning, plan to read, unknown
  }
}

/// One row of a MyAnimeList manga export.
class MalRow {
  const MalRow({required this.malId, required this.title, required this.status, this.chapters, this.volumes, this.score});
  final int malId;
  final String title;
  final String status;
  final int? chapters;
  final int? volumes;
  final int? score;
}

/// Parses MAL's manga list export (the .xml, or the .xml.gz MAL emails/downloads).
List<MalRow> parseMalExport(Uint8List bytes) {
  var data = bytes;
  if (data.length > 2 && data[0] == 0x1f && data[1] == 0x8b) {
    data = const GZipDecoder().decodeBytes(data);
  }
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(utf8.decode(data, allowMalformed: true));
  } catch (_) {
    throw const AppException("That file isn't a MyAnimeList export. Use the manga list file from MAL's export page.");
  }
  final rows = <MalRow>[];
  for (final m in doc.findAllElements('manga')) {
    String? text(String tag) => m.getElement(tag)?.innerText.trim();
    final id = int.tryParse(text('manga_mangadb_id') ?? '');
    if (id == null) continue;
    final score = int.tryParse(text('my_score') ?? '');
    rows.add(MalRow(
      malId: id,
      title: text('manga_title') ?? 'Untitled',
      status: text('my_status') ?? 'Plan to Read',
      chapters: int.tryParse(text('my_read_chapters') ?? ''),
      volumes: int.tryParse(text('my_read_volumes') ?? ''),
      score: score == 0 ? null : score,
    ));
  }
  if (rows.isEmpty && doc.findAllElements('anime').isNotEmpty) {
    throw const AppException('That looks like an anime list. Export your manga list from MAL instead.');
  }
  return rows;
}

/// What an import will do, shown to the reader before anything is written.
class ImportPlan {
  ImportPlan({required this.items, this.unmatched = const []});
  final List<ImportItem> items;

  /// Titles from the source that couldn't be matched to AniList (MAL only).
  final List<String> unmatched;

  Map<LibraryStatus, int> get countsByStatus {
    final out = {for (final s in LibraryStatus.values) s: 0};
    for (final i in items) {
      out[mapImportStatus(i.sourceStatus)] = out[mapImportStatus(i.sourceStatus)]! + 1;
    }
    return out;
  }

  int get scored => items.where((i) => (i.score ?? 0) > 0).length;
}

class Importer {
  Importer(this._anilist, this._library, this._ratings);
  final AniListService _anilist;
  final LibraryRepository _library;
  final RatingRepository _ratings;

  Future<ImportPlan> planFromAniList(String userName) async {
    if (userName.trim().isEmpty) throw const AppException('Enter an AniList username.');
    final items = await _anilist.userMangaList(userName);
    if (items.isEmpty) throw const AppException('That AniList manga list is empty.');
    return ImportPlan(items: items);
  }

  Future<ImportPlan> planFromMalExport(Uint8List bytes) async {
    final rows = parseMalExport(bytes);
    if (rows.isEmpty) throw const AppException('No manga found in that export file.');
    final matched = await _anilist.byMalIds([for (final r in rows) r.malId]);
    final items = <ImportItem>[];
    final unmatched = <String>[];
    for (final r in rows) {
      final m = matched[r.malId];
      if (m == null) {
        unmatched.add(r.title);
        continue;
      }
      items.add(ImportItem(manga: m, sourceStatus: r.status, chapters: r.chapters, volumes: r.volumes, score: r.score));
    }
    return ImportPlan(items: items, unmatched: unmatched);
  }

  /// Writes the plan. Returns how many library entries were added/updated.
  Future<int> run(ImportPlan plan, {bool includeScores = true, bool overwrite = false}) async {
    final written = await _library.importEntries([
      for (final i in plan.items)
        (
          manga: i.manga,
          status: mapImportStatus(i.sourceStatus),
          chapters: (i.chapters ?? 0) > 0 ? i.chapters : null,
          volumes: (i.volumes ?? 0) > 0 ? i.volumes : null,
        ),
    ], overwrite: overwrite);
    if (includeScores) {
      await _ratings.importRatings({
        for (final i in plan.items)
          if ((i.score ?? 0) > 0) i.manga.id: i.score!.clamp(1, 10),
      }, overwrite: overwrite);
    }
    return written;
  }
}
