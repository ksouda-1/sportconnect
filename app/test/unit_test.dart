import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sportconnect/api/api_client.dart';
import 'package:sportconnect/api/models.dart';
import 'package:sportconnect/app.dart';
import 'package:sportconnect/l10n/strings.dart';
import 'package:sportconnect/util/line_up.dart';
import 'package:sportconnect/state/session.dart';
import 'package:sportconnect/util/format.dart';
import 'package:sportconnect/util/validation.dart';

import 'fake_backend.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('translations', () {
    final placeholder = RegExp(r'\{\w+\}');

    test('every text is filled in, with the same placeholders in both languages', () {
      strings.forEach((key, text) {
        expect(text.$1, isNotEmpty, reason: key);
        expect(text.$2, isNotEmpty, reason: key);
        Set<String?> names(String s) => placeholder.allMatches(s).map((m) => m[0]).toSet();
        expect(names(text.$1), names(text.$2), reason: key);
      });
    });

    test('every key used in the code exists', () {
      final used = RegExp(r"\bt\(\s*'([a-zA-Z_]+)'");
      for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
        for (final m in used.allMatches(file.readAsStringSync())) {
          expect(strings, contains(m[1]), reason: file.path);
        }
      }
    });

    test('every error code of the backend has a message', () {
      final code = RegExp(r"'([A-Z]+(?:_[A-Z]+)+)'");
      const notShown = {'INVALID_JSON', 'TOKEN_USED', 'TOKEN_EXPIRED'}; // only on the page the email links to
      for (final file in Directory('../backend/src').listSync(recursive: true).whereType<File>()) {
        for (final m in code.allMatches(file.readAsStringSync())) {
          if (!notShown.contains(m[1])) expect(strings, contains('err_${m[1]}'), reason: file.path);
        }
      }
    });
  });

  group('what a user can do with a match', () {
    final fake = FakeBackend();
    Profile user({Map<String, dynamic>? campus, String id = 'u1'}) =>
        Profile.fromJson({...fake.me, 'id': id, 'campus': campus});
    Match match(Map<String, dynamic> changes) => Match.fromJson({...fake.match(), ...changes});
    final campusMatch = Match.fromJson(fake.match(campusOnly: true));

    test('guest, player, host', () {
      expect(match({}).actionFor(null), MatchAction.logIn);
      expect(match({}).actionFor(user()), MatchAction.join);
      expect(match({}).actionFor(user(id: 'h1')), MatchAction.cancel);
      fake.joined = true;
      expect(match({}).actionFor(user()), MatchAction.leave);
      expect(match({'status': 'full'}).actionFor(user()), MatchAction.leave);
      fake.joined = false;
    });

    test('closed matches', () {
      expect(match({'status': 'full'}).actionFor(user()), MatchAction.full);
      expect(match({'status': 'cancelled'}).actionFor(user(id: 'h1')), MatchAction.cancelled);
      expect(match({'status': 'completed'}).actionFor(user()), MatchAction.completed);
      expect(match({'has_started': true}).actionFor(user(id: 'h1')), MatchAction.started);
    });

    test('players of a finished match can rate for 24 hours', () {
      final fake = FakeBackend()
        ..joined = true
        ..played = true;
      expect(Match.fromJson(fake.match()).actionFor(user()), MatchAction.rate);
      expect(Match.fromJson(fake.match()).actionFor(user(id: 'x')), MatchAction.completed);
      expect(Match.fromJson(fake.match()).actionFor(null), MatchAction.completed);
      fake.revealed = true;
      expect(Match.fromJson(fake.match()).actionFor(user()), MatchAction.seeRatings);
    });

    test('campus-only matches', () {
      expect(campusMatch.actionFor(user()), MatchAction.verifyFirst);
      expect(campusMatch.actionFor(user(campus: {'university_id': 'uni2', 'university_name': 'İTÜ'})),
          MatchAction.otherCampus);
      expect(campusMatch.actionFor(user(campus: {'university_id': 'uni1', 'university_name': 'Altınbaş'})),
          MatchAction.join);
    });
  });

  test('days and times are in Istanbul, also around midnight', () {
    final t = DateTime.utc(2026, 12, 31, 21, 30); // 00:30 on 1 January in Istanbul
    expect(istanbul(t).hour, 0);
    expect(apiDate(nextDays(t).first), '2027-01-01');
    expect(nextDays(t), hasLength(14));
  });

  test('form checks', () {
    expect(checkPassword('short1!'), 'invalid_password_length');
    expect(checkPassword('NoDigits!'), 'invalid_password_digit');
    expect(checkPassword('NoSpecial1'), 'invalid_password_special');
    expect(checkPassword('Demo1234!'), isNull);
    expect(checkEmail('a@b'), isNotNull);
    expect(checkEmail(' a@b.com '), isNull);
    expect(checkEduEmail('me@gmail.com'), isNotNull);
    expect(checkEduEmail('me@ogr.altinbas.edu.tr'), isNull);
    expect(checkName('  '), isNotNull);
  });

  test('after login, only paths inside the app are allowed', () {
    expect(safeReturnPath('/matches/m1'), '/matches/m1');
    expect(safeReturnPath('//evil.com'), '/matches');
    expect(safeReturnPath('https://evil.com'), '/matches');
    expect(safeReturnPath('/login?from=/login'), '/matches');
    expect(safeReturnPath(null), '/matches');
  });

  group('API client and session', () {
    test('sends the token and only the filters that are set', () async {
      final fake = FakeBackend();
      final api = fake.client()..token = 'tok';
      await api.matches(const MatchFilters(district: 'Kadıköy', hasSpace: true));
      expect(fake.requests.single.headers['Authorization'], 'Bearer tok');
      expect(fake.requests.single.url.queryParameters, {'district': 'Kadıköy', 'has_space': 'true'});
    });

    test('an expired token logs out; a wrong password does not', () async {
      final fake = FakeBackend();
      final session = await fake.session(loggedIn: true);
      await session.start();
      expect(session.isLoggedIn, isTrue);

      fake.overrides['DELETE /me'] = apiError(401, 'INVALID_CREDENTIALS');
      await expectLater(session.api.deleteMe('wrong'), throwsA(isA<ApiException>()));
      expect(session.isLoggedIn, isTrue);

      fake.overrides['GET /me'] = apiError(401, 'INVALID_TOKEN');
      await expectLater(session.api.me(), throwsA(isA<ApiException>()));
      expect(session.isLoggedIn, isFalse);
      expect(session.api.token, isNull);
    });

    test('a saved but expired login starts the app logged out', () async {
      final fake = FakeBackend()..overrides['GET /me'] = apiError(401, 'INVALID_TOKEN');
      final session = await fake.session(loggedIn: true);
      await session.start();
      expect(session.status, SessionStatus.ready);
      expect(session.isLoggedIn, isFalse);
    });

    test('a server problem at startup keeps the saved login', () async {
      final fake = FakeBackend()..overrides['GET /me'] = apiError(500, 'SERVER_ERROR');
      final session = await fake.session(loggedIn: true);
      await session.start();
      expect(session.status, SessionStatus.offline);
      fake.overrides.clear();
      await session.start();
      expect(session.isLoggedIn, isTrue);
    });
  });

  group('line-up', () {
    RosterPlayer player(int i, [String? position, String? team]) => RosterPlayer.fromJson(
        {'id': '$i', 'full_name': 'P$i', 'position': position, 'team': team ?? (i.isEven ? 'A' : 'B')});

    test('has a spot or a place on the bench for everyone, in every format', () {
      formatCapacity.forEach((format, capacity) {
        final places = capacity.$2;
        expect(places - spotsFor(format).length, 2, reason: format);
        for (final position in [null, ...positions]) {
          final players = [for (var i = 0; i < places; i++) player(i, position)];
          expect(lineUp(format, players, places).nonNulls.toSet(), players.toSet(), reason: '$format $position');
        }
      });
    });

    test('nobody moves when someone joins', () {
      final players = [for (var i = 0; i < 16; i++) player(i, [null, ...positions][i % 5])];
      for (var n = 1; n < 16; n++) {
        final before = lineUp('7v7', players.sublist(0, n), 16);
        final after = lineUp('7v7', players.sublist(0, n + 1), 16);
        for (var i = 0; i < 16; i++) {
          if (before[i] != null) expect(after[i], before[i]);
        }
      }
    });

    test('puts players where they play, each on their own team\'s half', () {
      final result = lineUp('7v7', [player(1), player(2, 'goalkeeper'), player(3, 'goalkeeper'), player(4, 'goalkeeper')], 16);
      final spots = spotsFor('7v7');
      final goals = [for (var i = 0; i < spots.length; i++) if (spots[i].position == 'goalkeeper') result[i]?.id];
      expect(goals, unorderedEquals(['2', '3']));
      expect(result.take(7).nonNulls.map((p) => p.id), unorderedEquals(['2', '4']));
      expect(result.skip(7).take(7).nonNulls.map((p) => p.id), unorderedEquals(['1', '3']));
    });

    test('a team that fills up goes to its own place on the bench', () {
      final team = [for (var i = 0; i < 8; i++) player(i, null, 'B')];
      final result = lineUp('7v7', team, 16);
      expect(result.take(7).nonNulls, isEmpty);
      expect(result.skip(7).take(7).nonNulls.length, 7);
      expect([for (var i = 14; i < 16; i++) result[i]?.id], [null, '7']);
      expect([for (var i = 0; i < 16; i++) teamOfPlace('7v7', 16, i)].join(), 'AAAAAAABBBBBBBAB');
    });
  });
}
