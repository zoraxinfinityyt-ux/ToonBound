import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mangaverse/core/theme/app_theme.dart';
import 'package:mangaverse/widgets/community_widgets.dart';
import 'package:mangaverse/widgets/sheets.dart';
import 'package:mangaverse/widgets/states.dart';

Widget _wrap(Widget child) => MaterialApp(theme: AppTheme.dark(), home: Scaffold(body: child));

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('RatingMeter reports the tapped value and shows its label', (tester) async {
    int? value;
    await tester.pumpWidget(_wrap(StatefulBuilder(
      builder: (_, set) => RatingMeter(value: value, onChanged: (v) => set(() => value = v)),
    )));
    expect(find.text('Tap to rate'), findsOneWidget);
    await tester.tap(find.text('8'));
    await tester.pumpAndSettle();
    expect(value, 8);
    expect(find.text('8 / 10 · Very good'), findsOneWidget);
  });

  testWidgets('SpoilerGate hides content until tapped', (tester) async {
    await tester.pumpWidget(_wrap(const SpoilerGate(spoiler: true, child: Text('The twist is...'))));
    expect(find.text('The twist is...'), findsNothing);
    expect(find.text('Tap to reveal'), findsOneWidget);
    await tester.tap(find.text('Tap to reveal'));
    await tester.pump();
    expect(find.text('The twist is...'), findsOneWidget);
  });

  testWidgets('SpoilerGate shows content directly when not a spoiler', (tester) async {
    await tester.pumpWidget(_wrap(const SpoilerGate(spoiler: false, child: Text('Safe text'))));
    expect(find.text('Safe text'), findsOneWidget);
  });

  testWidgets('EmptyState action fires', (tester) async {
    var tapped = false;
    await tester.pumpWidget(_wrap(EmptyState(
      title: 'Nothing here',
      message: 'Go explore',
      actionLabel: 'Explore',
      onAction: () => tapped = true,
    )));
    await tester.tap(find.text('Explore'));
    expect(tapped, isTrue);
  });

  testWidgets('ErrorState shows offline copy and retry for network errors', (tester) async {
    var retried = false;
    await tester.pumpWidget(_wrap(ErrorState(error: Exception('SocketException: Failed host lookup'), onRetry: () => retried = true)));
    expect(find.text("You're offline"), findsOneWidget);
    await tester.tap(find.text('Try again'));
    expect(retried, isTrue);
  });
}
