import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sportconnect/app.dart';

import 'fake_backend.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting();
    // Real fonts, so that texts have their real width and layout problems show up
    for (final (family, files) in [
      ('Barlow', ['Barlow-Regular', 'Barlow-Medium', 'Barlow-SemiBold', 'Barlow-Bold']),
      ('SairaExtraCondensed', ['SairaExtraCondensed-ExtraBold']),
    ]) {
      final loader = FontLoader(family);
      for (final f in files) {
        loader.addFont(rootBundle.load('assets/fonts/$f.ttf'));
      }
      await loader.load();
    }
  });

  Future<void> open(
    WidgetTester tester,
    FakeBackend fake,
    String path, {
    bool loggedIn = false,
    String language = 'en',
    Size size = const Size(1200, 1400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final session = await fake.session(loggedIn: loggedIn, language: language);
    await tester.pumpWidget(SportConnectApp(session: session, initialLocation: path));
    await session.start();
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  testWidgets('a guest opens a match, logs in, comes back, joins and leaves', (tester) async {
    final fake = FakeBackend();
    await open(tester, fake, '/matches');
    await tester.ensureVisible(find.text('Beşiktaş Sahil Spor Tesisleri').first); // the last one is the pitch itself
    await tester.tap(find.text('Beşiktaş Sahil Spor Tesisleri').first);
    await tester.pumpAndSettle();
    expect(find.text('1 of 16'), findsOneWidget);

    await tap(tester, 'Log in to join');
    await tester.enterText(find.byType(TextFormField).at(0), 'can@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'Demo1234!');
    await tester.testTextInput.receiveAction(TextInputAction.done); // the Enter key
    await tester.pumpAndSettle();

    await tap(tester, 'Join match');
    expect(find.text('2 of 16'), findsOneWidget);
    expect(find.text('You'), findsOneWidget);

    await tap(tester, 'Leave match');
    expect(find.text('Leave this match?'), findsOneWidget);
    await tap(tester, 'Leave match');
    expect(find.text('1 of 16'), findsOneWidget);
    expect(find.text('Join match'), findsOneWidget);
  });

  testWidgets('a shirt shows the player; an empty shirt joins the match', (tester) async {
    final fake = FakeBackend();
    await open(tester, fake, '/matches/m1', loggedIn: true);
    await tap(tester, 'Ali');
    expect(find.text('Ali Yılmaz'), findsOneWidget);
    expect(find.text('Goalkeeper, Host'), findsOneWidget);
    await tap(tester, 'Close');

    expect(find.text('Free'), findsNWidgets(15));
    await tap(tester, 'Free');
    expect(fake.joined, isTrue);
    expect(find.text('Free'), findsNWidgets(14));
    await tap(tester, 'Free'); // already in: nothing happens
    expect(find.text('2 of 16'), findsOneWidget);
  });

  testWidgets('after a match, players rate each other', (tester) async {
    final fake = FakeBackend()
      ..joined = true
      ..played = true;
    await open(tester, fake, '/my', loggedIn: true);
    await tap(tester, 'Past');
    expect(find.text('Rate the players'), findsOneWidget);
    await tap(tester, 'Beşiktaş Sahil Spor Tesisleri');
    await tap(tester, 'Rate the players');
    expect(find.text('0 of 2 rated'), findsOneWidget);
    expect(find.text('On time'), findsNothing); // tags come after the stars

    await tester.tap(find.bySemanticsLabel('4 of 5 stars').first);
    await tester.pumpAndSettle();
    await tap(tester, 'On time');
    await tester.tap(find.text("Didn't come").last);
    await tester.pumpAndSettle();
    expect(find.text('2 of 2 rated'), findsOneWidget);
    await tap(tester, 'Save ratings');
    expect(find.text('Ratings saved'), findsOneWidget);
    expect(fake.given, [
      {'player_id': 'h1', 'score': 4, 'tag': 'on_time'},
      {'player_id': 'p3', 'score': null, 'tag': 'no_show'},
    ]);
    expect(find.text('2 of 2 rated'), findsOneWidget);
  });

  testWidgets('after the reveal, the results are shown', (tester) async {
    final fake = FakeBackend()
      ..joined = true
      ..played = true
      ..revealed = true
      ..given = [{'player_id': 'h1', 'score': 4, 'tag': 'on_time'}];
    await open(tester, fake, '/matches/m1', loggedIn: true);
    await tap(tester, 'See ratings');
    expect(find.text('4.5'), findsOneWidget);
    expect(find.text('out of 5, from 2 players'), findsOneWidget);
    expect(find.text('Abdurrahman Büyükkahramanoğlu'), findsOneWidget); // didn't come
    expect(find.text('Save ratings'), findsNothing);
  });

  testWidgets('a profile shows the reliability score and missed matches', (tester) async {
    await open(tester, FakeBackend(), '/players/h1', loggedIn: true);
    expect(find.text('4.3'), findsOneWidget);
    expect(find.text('Missed 1 match'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await open(tester, FakeBackend(), '/profile', loggedIn: true);
    expect(find.text('New member: everyone starts at 4.0'), findsOneWidget);
  });

  testWidgets('the filters on the home page ask the server', (tester) async {
    final fake = FakeBackend();
    await open(tester, fake, '/matches');
    expect(find.text('Take a spot'), findsOneWidget);
    await tap(tester, 'With space');
    await tap(tester, 'All districts');
    await tap(tester, 'Beşiktaş');
    expect(fake.requests.last.url.queryParameters, {'has_space': 'true', 'district': 'Beşiktaş'});
  });

  testWidgets('the headline does not offer a match you are already in', (tester) async {
    await open(tester, FakeBackend()..joined = true, '/matches', loggedIn: true);
    expect(find.text('Take a spot'), findsNothing);
    expect(find.text('Football in Istanbul, any night'), findsOneWidget);
  });

  testWidgets('the home page explains what went wrong', (tester) async {
    await open(tester, FakeBackend()..overrides['GET /venues'] = apiError(404, 'NOT_FOUND'), '/matches');
    expect(find.text('This no longer exists.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('losing the last spot explains why', (tester) async {
    final fake = FakeBackend()..overrides['POST /matches/m1/join'] = apiError(409, 'MATCH_FULL');
    await open(tester, fake, '/matches/m1', loggedIn: true);
    await tap(tester, 'Join match');
    expect(find.text('Someone just took the last spot.'), findsOneWidget);
  });

  testWidgets('host a match on a free hour', (tester) async {
    final fake = FakeBackend();
    await open(tester, fake, '/venues/v1', loggedIn: true);
    await tap(tester, 'Free');
    await tap(tester, '7v7');
    expect(find.text('12–16 players, including you'), findsOneWidget);
    await tap(tester, 'Create match');
    final sent = jsonDecode(fake.requests.firstWhere((r) => r.method == 'POST').body);
    expect(sent, {'slot_id': 's1', 'format': '7v7', 'skill_level': null, 'description': null, 'is_campus_only': false});
    expect(find.text('Bring a dark shirt.'), findsOneWidget);
  });

  testWidgets('a pitch shows its phone, that the price is a guess, and that nothing is really booked', (tester) async {
    await open(tester, FakeBackend(), '/venues/v1');
    expect(find.text('(0212) 000 00 00'), findsOneWidget);
    expect(find.text('About ₺1,400 per hour (estimate)'), findsOneWidget);
    expect(find.textContaining('Demo:'), findsOneWidget);
  });

  testWidgets('registering checks the form and the privacy notice first', (tester) async {
    final fake = FakeBackend();
    await open(tester, fake, '/register');
    await tap(tester, 'Create account');
    expect(find.text('Enter your name (at most 100 characters)'), findsOneWidget);
    expect(find.text('Use at least 8 characters'), findsOneWidget);
    expect(find.text('You need to accept the privacy notice'), findsOneWidget);
    expect(fake.requests.where((r) => r.method == 'POST'), isEmpty);

    await tester.enterText(find.byType(TextFormField).at(0), 'Can Öztürk');
    await tester.enterText(find.byType(TextFormField).at(1), 'can@example.com');
    await tester.enterText(find.byType(TextFormField).at(2), 'Demo1234!');
    await tester.tap(find.byType(Checkbox));
    await tap(tester, 'Create account');
    expect(find.text('Take a spot'), findsOneWidget);
  });

  testWidgets('private pages ask for a login; logging out returns to the matches', (tester) async {
    await open(tester, FakeBackend(), '/my');
    expect(find.text('Log in to play'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await open(tester, FakeBackend(), '/profile', loggedIn: true);
    await tap(tester, 'Log out');
    expect(find.text('Take a spot'), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
  });

  testWidgets('switching the language', (tester) async {
    await open(tester, FakeBackend(), '/matches');
    await tap(tester, 'TR');
    expect(find.text('Yerini al'), findsOneWidget);
    expect(find.textContaining('15 kişilik yer var'), findsOneWidget);
  });

  // A layout that doesn't fit throws an overflow error, which fails the test
  for (final language in ['en', 'tr']) {
    for (final size in const [Size(360, 740), Size(800, 900), Size(1280, 800)]) {
      testWidgets('all pages fit: $language, ${size.width.toInt()} px wide', (tester) async {
        for (final path in [
          '/matches', '/matches/m1', '/venues', '/venues/v1', '/players/h1', '/my', '/profile', '/notifications',
        ]) {
          await open(tester, FakeBackend()..joined = true, path, loggedIn: true, language: language, size: size);
          expect(tester.takeException(), isNull, reason: path);
          await tester.pumpWidget(const SizedBox());
        }
        for (final revealed in [false, true]) {
          for (final path in ['/matches/m1', '/matches/m1/rate', '/my']) {
            final fake = FakeBackend()
              ..joined = true
              ..played = true
              ..revealed = revealed
              ..given = [{'player_id': 'h1', 'score': 4, 'tag': 'on_time'}, {'player_id': 'p3', 'score': null, 'tag': 'no_show'}];
            await open(tester, fake, path, loggedIn: true, language: language, size: size);
            expect(tester.takeException(), isNull, reason: path);
            await tester.pumpWidget(const SizedBox());
          }
        }
        for (final path in ['/matches', '/login', '/register']) {
          await open(tester, FakeBackend(), path, language: language, size: size);
          expect(tester.takeException(), isNull, reason: path);
          await tester.pumpWidget(const SizedBox());
        }
      });
    }
  }
}
