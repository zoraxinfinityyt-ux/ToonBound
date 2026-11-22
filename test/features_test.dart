import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:toonbound/core/errors.dart';
import 'package:toonbound/core/l10n.dart';
import 'package:toonbound/core/theme/app_theme.dart';
import 'package:toonbound/data/badges.dart';
import 'package:toonbound/data/importer.dart';
import 'package:toonbound/data/models/social.dart';
import 'package:toonbound/features/profile/badges.dart';
import 'package:toonbound/widgets/sheets.dart';
import 'package:toonbound/widgets/rich_post_text.dart';
import 'package:toonbound/widgets/states.dart';

const _malXml = '''<?xml version="1.0" encoding="UTF-8" ?>
<myanimelist>
  <myinfo><user_export_type>2</user_export_type></myinfo>
  <manga>
    <manga_mangadb_id>2</manga_mangadb_id>
    <manga_title><![CDATA[Berserk]]></manga_title>
    <my_read_volumes>12</my_read_volumes>
    <my_read_chapters>100</my_read_chapters>
    <my_score>10</my_score>
    <my_status>Reading</my_status>
  </manga>
  <manga>
    <manga_mangadb_id>13</manga_mangadb_id>
    <manga_title><![CDATA[One Piece]]></manga_title>
    <my_read_volumes>0</my_read_volumes>
    <my_read_chapters>0</my_read_chapters>
    <my_score>0</my_score>
    <my_status>Plan to Read</my_status>
  </manga>
  <manga><manga_title>No id, skipped</manga_title></manga>
</myanimelist>''';

Widget _wrap(Widget child, {bool dark = true}) =>
    MaterialApp(theme: dark ? AppTheme.dark() : AppTheme.light(), home: Scaffold(body: Center(child: child)));

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('Import status mapping', () {
    test('maps AniList and MAL statuses onto the four shelves', () {
      expect(mapImportStatus('CURRENT'), LibraryStatus.reading);
      expect(mapImportStatus('REPEATING'), LibraryStatus.reading);
      expect(mapImportStatus('PAUSED'), LibraryStatus.reading);
      expect(mapImportStatus('On-Hold'), LibraryStatus.reading);
      expect(mapImportStatus('COMPLETED'), LibraryStatus.completed);
      expect(mapImportStatus('Dropped'), LibraryStatus.dropped);
      expect(mapImportStatus('PLANNING'), LibraryStatus.wantToRead);
      expect(mapImportStatus('Plan to Read'), LibraryStatus.wantToRead);
      expect(mapImportStatus('something new'), LibraryStatus.wantToRead);
    });
  });

  group('MAL export parser', () {
    test('parses plain XML, skipping rows without an id and zero scores', () {
      final rows = parseMalExport(Uint8List.fromList(utf8.encode(_malXml)));
      expect(rows, hasLength(2));
      expect(rows[0].malId, 2);
      expect(rows[0].title, 'Berserk');
      expect(rows[0].chapters, 100);
      expect(rows[0].volumes, 12);
      expect(rows[0].score, 10);
      expect(rows[1].score, isNull);
      expect(rows[1].status, 'Plan to Read');
    });

    test('parses gzipped exports', () {
      final gz = const GZipEncoder().encode(utf8.encode(_malXml));
      expect(parseMalExport(Uint8List.fromList(gz)), hasLength(2));
    });

    test('rejects anime lists and junk with a friendly message', () {
      const anime = '<myanimelist><anime><series_animedb_id>1</series_animedb_id></anime></myanimelist>';
      expect(() => parseMalExport(Uint8List.fromList(utf8.encode(anime))), throwsA(isA<AppException>()));
      expect(() => parseMalExport(Uint8List.fromList(utf8.encode('not xml <<<'))), throwsA(isA<AppException>()));
    });
  });

  group('Post markup', () {
    test('stripPostMarkup removes formatting and hides spoilers', () {
      expect(stripPostMarkup('**Bold** and *it* and _it2_ ||Guts dies||'), 'Bold and it and it2 [spoiler]');
      expect(stripPostMarkup('2 * 3 * 4'), '2 * 3 * 4');
      expect(stripPostMarkup('snake_case_name'), 'snake_case_name');
    });

    testWidgets('RichPostText hides a spoiler until tapped', (tester) async {
      await tester.pumpWidget(_wrap(const RichPostText('Before ||the twist|| after')));
      final rich = tester.widget<RichText>(find.byType(RichText).first);
      final spans = <TextSpan>[];
      rich.text.visitChildren((s) {
        if (s is TextSpan && s.text == 'the twist') spans.add(s);
        return true;
      });
      expect(spans.single.style?.color, Colors.transparent);
    });

    testWidgets('FormattingToolbar wraps the selection', (tester) async {
      final ctrl = TextEditingController(text: 'hello world');
      ctrl.selection = const TextSelection(baseOffset: 6, extentOffset: 11);
      await tester.pumpWidget(_wrap(SizedBox(width: 400, child: FormattingToolbar(controller: ctrl))));
      await tester.tap(find.byTooltip('Bold'));
      expect(ctrl.text, 'hello **world**');
      await tester.tap(find.byTooltip('Spoiler'));
      expect(ctrl.text, 'hello **world**||spoiler||');
    });
  });

  group('Badges', () {
    BadgeStats stats(Map<String, Object?> m) => BadgeStats({
          'joined_at': DateTime.now().subtract(const Duration(days: 400)).toIso8601String(),
          'library_visible': true,
          ...m,
        });

    test('tiers follow thresholds', () {
      final all = evaluateBadges(stats({'library_total': 60, 'completed': 0, 'reviews': 1, 'followers': 0}));
      EarnedBadge b(String id) => all.firstWhere((e) => e.def.id == id);
      expect(b('collector').tierName, 'Silver');
      expect(b('collector').nextTarget, 150);
      expect(b('critic').tierName, 'Bronze');
      expect(b('finisher').earned, isFalse);
      expect(b('veteran').tierName, 'Gold');
      expect(all.first.earned, isTrue, reason: 'earned badges sort first');
    });

    test('private libraries hide library badges', () {
      final all = evaluateBadges(BadgeStats(const {'library_visible': false, 'reviews': 3}));
      expect(all.any((e) => e.def.id == 'collector'), isFalse);
      expect(all.any((e) => e.def.id == 'critic'), isTrue);
    });
  });

  group('Accessibility guidelines', () {
    for (final dark in [true, false]) {
      final theme = dark ? 'dark' : 'light';

      testWidgets('rating meter and empty state meet tap-target and label guidelines ($theme)', (tester) async {
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(_wrap(
            dark: dark,
            Column(mainAxisSize: MainAxisSize.min, children: [
              RatingMeter(value: 7, onChanged: (_) {}),
              EmptyState(title: 'Nothing yet', message: 'Add something', actionLabel: 'Explore', onAction: () {}),
            ])));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });

      testWidgets('formatting toolbar and badge medal are labeled ($theme)', (tester) async {
        final handle = tester.ensureSemantics();
        final badge = evaluateBadges(BadgeStats(const {'library_visible': true, 'reviews': 12})).firstWhere((b) => b.def.id == 'critic');
        await tester.pumpWidget(_wrap(
            dark: dark,
            Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(width: 420, child: FormattingToolbar(controller: TextEditingController())),
              BadgeMedal(badge: badge, onTap: () {}),
            ])));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        expect(find.bySemanticsLabel(RegExp('Critic, Silver')), findsOneWidget);
        handle.dispose();
      });
    }

    testWidgets('layout survives 2x text scaling', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: MediaQuery(
          data: const MediaQueryData(size: Size(360, 800), textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: Column(children: [
                RatingMeter(value: 9, onChanged: (_) {}),
                const EmptyState(title: 'Your library is empty', message: 'Search for a manga to start tracking.'),
                FormattingToolbar(controller: TextEditingController()),
              ]),
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
    });
  });

  group('Localization', () {
    test('Hindi and Japanese resolve and drive enum labels', () {
      expect(AppLocalizations.supportedLocales.map((l) => l.languageCode), containsAll(['en', 'hi', 'ja']));
      setCurrentL10n(lookupAppLocalizations(const Locale('ja')));
      expect(LibraryStatus.reading.label, '読んでいる');
      setCurrentL10n(lookupAppLocalizations(const Locale('hi')));
      expect(LibraryStatus.completed.label, 'पूरा हुआ');
      setCurrentL10n(lookupAppLocalizations(const Locale('en')));
      expect(LibraryStatus.wantToRead.label, 'Want to Read');
    });
  });
}
