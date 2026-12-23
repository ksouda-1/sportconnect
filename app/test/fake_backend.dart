import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sportconnect/api/api_client.dart';
import 'package:sportconnect/state/session.dart';

/// Answers like the real API, from memory, so the app can be tested without a server.
class FakeBackend {
  final requests = <http.Request>[];

  /// Forced answers: 'POST /matches/m1/join' → (status, body).
  final overrides = <String, (int, Object)>{};

  DateTime get start => _now.add(played ? Duration(hours: revealed ? -30 : -3) : const Duration(days: 2));
  final _now = DateTime.now().toUtc();
  bool joined = false;

  /// The logged-in player's team once joined. The host plays in team A.
  String myTeam = 'B';

  /// Chat messages by room: 'all', 'A' and 'B'.
  final chat = <String, List<Map<String, dynamic>>>{'all': [], 'A': [], 'B': []};

  void say(String room, String body, {String userId = 'h1', String name = 'Ali Yılmaz'}) => chat[room]!.add({
        'id': chat.values.fold(0, (n, l) => n + l.length) + 1, 'body': body,
        'created_at': _now.toIso8601String(), 'user': {'id': userId, 'full_name': name}, 'is_mine': userId == 'u1',
      });

  /// The match was played: open for ratings, or (revealed) with its results.
  bool played = false;
  bool revealed = false;
  Map<String, dynamic> given = {'match_score': null, 'honors': [], 'no_shows': []};

  /// There is an unread invitation to rate the match.
  bool invited = false;
  Map<String, dynamic>? campus;

  Map<String, dynamic> get me => {
        'id': 'u1', 'full_name': 'Can Öztürk', 'email': 'can@example.com', 'district': 'Şişli',
        'position': 'defender', 'skill_level': 'advanced', 'campus': campus, 'edu_email': null,
        'member_since': '2026-10-01T10:00:00.000Z',
        'reliability': {'score': 4, 'is_new': true, 'rated_matches': 0, 'no_shows': 0, 'honors': 0},
      };

  Map<String, dynamic> match({String status = 'open', bool campusOnly = false}) => {
        'id': 'm1', 'format': '7v7', 'status': played ? 'completed' : status, 'has_started': played,
        'start_time': start.toIso8601String(), 'end_time': start.add(const Duration(hours: 1)).toIso8601String(),
        'skill_level': 'intermediate', 'description': 'Bring a dark shirt.', 'is_campus_only': campusOnly,
        'campus': campusOnly ? {'university_id': 'uni1', 'university_name': 'Altınbaş Üniversitesi'} : null,
        'player_count': joined ? 2 : 1, 'min_players': 12, 'max_players': 16, 'spots_left': joined ? 14 : 15,
        'team_size': 8,
        'to_rate': played && !revealed,
        'price': 1400, 'price_per_player': joined ? 700 : 1400,
        'host': {'id': 'h1', 'full_name': 'Ali Yılmaz'},
        'venue': {
          'id': 'v1', 'name': 'Beşiktaş Sahil Spor Tesisleri', 'district': 'Beşiktaş',
          'address': 'Çırağan Cad. No:45, Beşiktaş, İstanbul', 'pitch_type': 'Outdoor Artificial Turf', 'phone': '(0212) 000 00 00', 'is_estimate': true,
        },
        'players': [
          {'id': 'h1', 'full_name': 'Ali Yılmaz', 'position': 'goalkeeper', 'skill_level': null, 'is_host': true, 'team': 'A'},
          if (played) {'id': 'p3', 'full_name': 'Abdurrahman Büyükkahramanoğlu', 'position': null, 'skill_level': null, 'is_host': false, 'team': 'B'},
          if (joined) {'id': 'u1', 'full_name': 'Can Öztürk', 'position': null, 'skill_level': null, 'is_host': false, 'team': myTeam},
        ],
      };

  final venue = {
    'id': 'v1', 'name': 'Beşiktaş Sahil Spor Tesisleri', 'district': 'Beşiktaş', 'address': 'Çırağan Cad. No:45',
    'pitch_type': 'Indoor Synthetic', 'formats': ['5v5', '7v7'], 'base_price_per_hour': 1400.0,
    'open_hour': 9, 'close_hour': 23, 'phone': '(0212) 000 00 00', 'is_estimate': true,
    'photo_url': null, 'photo_credit': null,
  };

  Future<http.Response> _answer(http.Request request) async {
    requests.add(request);
    final call = '${request.method} ${request.url.path.replaceFirst('/api/v1', '')}';
    final forced = overrides[call];
    if (forced != null) return _json(forced.$1, forced.$2);
    Map<String, dynamic> body() => request.body.isEmpty ? {} : jsonDecode(request.body);
    if (call == 'POST /matches/m1/join') {
      joined = true;
      myTeam = body()['team'] ?? 'B';
    }
    if (call == 'POST /matches/m1/team') myTeam = body()['team'];
    if (call == 'GET /matches/m1/chat' || call == 'POST /matches/m1/chat') {
      if (!joined) return _json(403, {'error': {'code': 'NOT_IN_MATCH', 'message': 'not in match'}});
      final room = (call.startsWith('GET') ? request.url.queryParameters['room'] : body()['room']) == 'team' ? myTeam : 'all';
      if (call.startsWith('POST')) {
        say(room, body()['body'], userId: 'u1', name: 'Can Öztürk');
        return _json(201, {'message': chat[room]!.last});
      }
      final after = int.tryParse(request.url.queryParameters['after'] ?? '') ?? 0;
      return _json(200, {
        'room': request.url.queryParameters['room'], 'team': myTeam, 'can_post': true,
        'messages': [for (final m in chat[room]!) if ((m['id'] as int) > after) m],
      });
    }
    if (call == 'POST /matches/m1/leave') joined = false;
    if (call == 'PUT /matches/m1/ratings') given = jsonDecode(request.body);
    if (call == 'PUT /matches/m1/ratings' || call == 'POST /notifications/n2/read') invited = false;
    return switch (call) {
      'POST /auth/login' => _json(200, {'token': 'tok', 'user': me}),
      'POST /auth/register' => _json(201, {'token': 'tok', 'user': me}),
      'POST /auth/forgot-password' => _json(202, {'sent': true, 'expires_in_minutes': 30}),
      'POST /auth/reset-password' => _json(200, {'token': 'tok2', 'user': me}),
      'GET /me' || 'PATCH /me' => _json(200, {'user': me}),
      'GET /matches' => _json(200, {'matches': [match()]}),
      'GET /me/matches' => _json(200, {'matches': [if (joined) match()]}),
      'GET /matches/m1' || 'POST /matches/m1/join' || 'POST /matches/m1/leave' || 'POST /matches/m1/team' =>
        _json(200, {'match': match()}),
      'GET /matches/m1/ratings' || 'PUT /matches/m1/ratings' => _json(200, {
          'ratings': {
            'status': revealed ? 'revealed' : 'open',
            'closes_at': start.add(const Duration(hours: 25)).toIso8601String(),
            'players': ['h1', 'p3'],
            'given': given,
            'results': revealed ? {'match_raters': 2, 'match_average': 4.5, 'honors': 3, 'no_shows': ['p3']} : null,
          },
        }),
      'POST /matches' => _json(201, {'match': match()}),
      'GET /venues' => _json(200, {'venues': [venue]}),
      'GET /venues/v1' => _json(200, {'venue': venue}),
      'GET /venues/v1/slots' => _json(200, {
          'slots': [
            {
              'id': 's1', 'start_time': start.toIso8601String(), 'price': 1400,
              'end_time': start.add(const Duration(hours: 1)).toIso8601String(), 'status': 'open', 'match': null,
            },
          ],
        }),
      'POST /notifications/n2/read' => http.Response('', 204),
      'GET /users/h1' => _json(200, {
          'user': {
            'id': 'h1', 'full_name': 'Ali Yılmaz', 'district': null, 'position': 'goalkeeper', 'skill_level': null,
            'campus': null, 'member_since': '2026-10-01T10:00:00.000Z',
            'reliability': {'score': 4.3, 'is_new': false, 'rated_matches': 5, 'no_shows': 1, 'honors': 12},
          },
        }),
      'GET /notifications' => _json(200, {
          'notifications': [
            {
              'id': 'n1', 'type': 'player_left', 'read_at': null, 'created_at': start.toIso8601String(),
              'payload': {
                'match_id': 'm1', 'venue_name': 'Beşiktaş Sahil Spor Tesisleri', 'late': true,
                'start_time': start.toIso8601String(), 'player_name': 'Ayşe Demir',
              },
            },
            {
              'id': 'n2', 'type': 'ratings_open', 'read_at': invited ? null : start.toIso8601String(), 'created_at': start.toIso8601String(),
              'payload': {'match_id': 'm1', 'venue_name': 'Göztepe Spor Tesisleri', 'start_time': start.toIso8601String()},
            },
          ],
          'unread_count': 1,
        }),
      _ => _json(404, {'error': {'code': 'NOT_FOUND', 'message': call}}),
    };
  }

  static http.Response _json(int status, Object body) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

  ApiClient client() => ApiClient(client: MockClient(_answer), baseUrl: 'http://test/api/v1');

  Future<Session> session({bool loggedIn = false, String language = 'en'}) async {
    SharedPreferences.setMockInitialValues({'locale': language, if (loggedIn) 'token': 'tok'});
    return Session(client(), await SharedPreferences.getInstance());
  }
}

(int, Object) apiError(int status, String code) => (status, {'error': {'code': code, 'message': code}});
