import 'dart:convert';

import 'package:aikatsu/pages/calendar.dart';
import 'package:aikatsu/pages/downloads.dart';
import 'package:aikatsu/pages/home.dart';
import 'package:aikatsu/pages/library.dart';
import 'package:aikatsu/pages/onboarding.dart';
import 'package:aikatsu/src/rust/frb_generated.dart';
import 'package:aikatsu/theme.dart';
import 'package:aikatsu/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _Backend extends Fake implements RustLibApi {
  List<dynamic> history = [];

  @override
  Future<String> crateApiCall({required String method, required String args}) async => jsonEncode(switch (method) {
    'discover' => {
      'schedule': [
        {
          'episode': 5,
          'airing_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 - 1800,
          'anime': {'anilist_id': 1, 'title_romaji': 'Sakura Trick', 'title_english': 'Sakura Trick', 'cover': '', 'genres': ['Romance'], 'score': 74},
        },
      ],
      'trending': [
        {
          'anilist_id': 154587,
          'title_romaji': 'Sousou no Frieren',
          'title_english': "Frieren: Beyond Journey's End",
          'cover': '',
          'banner': '',
          'description': 'An elf mage outlives her party and reflects on time.',
          'genres': ['Adventure', 'Fantasy'],
          'score': 93,
        },
      ],
      'coming_soon': [],
    },
    'localLibrary' => {
      'folders': [
        {'path': '/storage/Anime', 'available': true, 'anime': 1},
      ],
      'series': [
        {'name': 'Local Show', 'path': '/storage/Anime/Local Show', 'root': '/storage/Anime', 'available': true, 'episodes': 12, 'meta': null},
      ],
      'unreachable': [],
    },
    'matchLocal' => {},
    'schedule' => [
      {
        'episode': 3,
        'airing_at': DateTime.now().millisecondsSinceEpoch ~/ 1000,
        'anime': {'anilist_id': 2, 'title_romaji': 'Kusuriya no Hitorigoto', 'title_english': 'The Apothecary Diaries', 'cover': ''},
      },
    ],
    _ => {},
  });

  @override
  String crateApiGet({required String method, required String args}) => jsonEncode(switch (method) {
    'history' => history,
    'settings' => {'autoplay': 'false', 'theme': 'dark', 'disabledSources': '', 'onboarded': 'true'},
    'setSetting' => null,
    'sources' => [
      {'key': 'kyoko/samehadaku', 'name': 'Samehadaku'},
    ],
    'library' => [
      {
        'source': 'kyoko/samehadaku',
        'series_name': 'Frieren',
        'series_url': 'https://example/frieren',
        'size': 314572800,
        'meta': {'title_english': 'Frieren', 'cover': '', 'anilist_id': 154587},
        'episodes': [
          {'episode_number': 1, 'episode_url': 'ep1', 'path': '/videos/ep1.mp4'},
        ],
      },
    ],
    'watchlist' => [
      {'series_key': 'anilist:154587', 'anilist_id': 154587, 'status': 'watching', 'title': 'Frieren', 'cover': '', 'source': 'kyoko/samehadaku', 'series_url': 'https://example/frieren', 'total_episodes': 28},
    ],
    'downloads' => [
      {'id': 2, 'title': 'Frieren', 'episode': 2, 'state': 'downloading', 'bytes': 52428800, 'total': 104857600, 'speed': 4194304, 'progress': 0.5, 'path': '/videos/ep2.mp4'},
      {'id': 1, 'title': 'Frieren', 'episode': 1, 'state': 'done', 'bytes': 104857600, 'total': 104857600, 'speed': 0, 'progress': 1.0, 'path': '/videos/ep1.mp4'},
    ],
    _ => null,
  });
}

void main() {
  setUpAll(() => (FontLoader('GoogleSansFlex')..addFont(rootBundle.load('assets/fonts/GoogleSansFlex.ttf'))).load());

  late _Backend backend;
  setUp(() {
    backend = _Backend();
    RustLib.initMock(api: backend);
  });
  tearDown(RustLib.dispose);

  for (final (size, scale, brightness) in [
    (const Size(360, 760), 1.0, Brightness.dark),
    (const Size(320, 700), 1.3, Brightness.light),
    (const Size(800, 600), 1.0, Brightness.dark),
  ]) {
    testWidgets('Home, Library, Downloads, Schedule, and Onboarding render cleanly at $size (${scale}x, ${brightness.name})', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Widget wrap(Widget home) => MaterialApp(
        theme: buildTheme(brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true, textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(body: home),
      );

      // Home welcome header
      String? searched;
      await tester.pumpWidget(wrap(HomePage(onSearch: (q) => searched = q)));
      await tester.pumpAndSettle();
      expect(find.text("Frieren: Beyond Journey's End"), findsWidgets);
      await tester.tap(find.text('Find something to watch'));
      expect(searched, '');
      expect(tester.takeException(), isNull);

      // Library with StateBand
      await tester.pumpWidget(wrap(const LibraryPage()));
      await tester.pumpAndSettle();
      expect(find.byType(StateBand), findsOneWidget);
      expect(find.textContaining('1 local'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Downloads with StateBand and filter segments
      await tester.pumpWidget(wrap(const DownloadsPage()));
      await tester.pumpAndSettle();
      expect(find.byType(StateBand), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      await tester.tap(find.text('Finished'));
      await tester.pumpAndSettle();
      expect(find.text('50%'), findsNothing);
      expect(tester.takeException(), isNull);

      // Schedule with day capsules
      await tester.pumpWidget(wrap(CalendarPage(onSearch: (_) {})));
      await tester.pumpAndSettle();
      expect(find.text('The Apothecary Diaries'), findsOneWidget);
      expect(find.byType(Ambient), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Onboarding with ScallopBadge
      await tester.pumpWidget(wrap(OnboardingPage(onDone: () {})));
      await tester.pumpAndSettle();
      expect(find.text('Every source, one search'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
