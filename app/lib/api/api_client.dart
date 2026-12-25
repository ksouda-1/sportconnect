import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

/// Where the backend runs. Override with: flutter run --dart-define=API_URL=https://...
const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://localhost:5000/api/v1');

/// An error answer from the API. [code] is stable and gets translated (see l10n/strings.dart).
class ApiException implements Exception {
  ApiException(this.status, this.code, [this.fields = const {}]);

  /// The server could not be reached at all.
  ApiException.network() : this(0, 'NETWORK');

  final int status;
  final String code;

  /// Names of the form fields the server rejected, with an English explanation.
  final Map<String, String> fields;

  @override
  String toString() => 'ApiException($status, $code)';
}

/// All calls to the backend go through this class.
class ApiClient {
  ApiClient({http.Client? client, this.baseUrl = apiUrl}) : _http = client ?? http.Client();

  final http.Client _http;
  final String baseUrl;

  /// Sent with every request once the user is logged in.
  String? token;

  /// Called when the server no longer accepts our token.
  void Function()? onSessionExpired;

  // ---- Accounts ----
  Future<(String, Profile)> login(String email, String password) async =>
      _tokenAndUser(await _send('POST', '/auth/login', body: {'email': email, 'password': password}));

  Future<(String, Profile)> register({
    required String email,
    required String password,
    required String fullName,
    String? district,
  }) async =>
      _tokenAndUser(await _send('POST', '/auth/register', body: {
        'email': email,
        'password': password,
        'full_name': fullName,
        'district': district,
        'privacy_accepted': true,
      }));

  /// Sends a reset link if the address has an account. The answer is the same either way.
  Future<void> forgotPassword(String email) => _send('POST', '/auth/forgot-password', body: {'email': email});

  Future<(String, Profile)> resetPassword(String token, String password) async =>
      _tokenAndUser(await _send('POST', '/auth/reset-password', body: {'token': token, 'password': password}));

  Future<Profile> me() async => Profile.fromJson((await _send('GET', '/me'))['user']);

  Future<Profile> updateMe(Map<String, String?> changes) async =>
      Profile.fromJson((await _send('PATCH', '/me', body: changes))['user']);

  Future<void> deleteMe(String password) => _send('DELETE', '/me', body: {'password': password});

  /// The KVKK export, as nicely indented JSON text.
  Future<String> exportMe() async => const JsonEncoder.withIndent('  ').convert(await _send('GET', '/me/export'));

  Future<void> requestVerification(String eduEmail) =>
      _send('POST', '/verification', body: {'edu_email': eduEmail});

  Future<Profile> player(String id) async => Profile.fromJson((await _send('GET', '/users/$id'))['user']);

  // ---- Venues ----
  Future<List<Venue>> venues() async => _list((await _send('GET', '/venues'))['venues'], Venue.fromJson);

  Future<Venue> venue(String id) async => Venue.fromJson((await _send('GET', '/venues/$id'))['venue']);

  Future<List<Slot>> slots(String venueId, String date) async =>
      _list((await _send('GET', '/venues/$venueId/slots', query: {'date': date}))['slots'], Slot.fromJson);

  // ---- Matches ----
  Future<List<Match>> matches(MatchFilters filters) async =>
      _list((await _send('GET', '/matches', query: filters.toQuery()))['matches'], Match.fromJson);

  Future<List<Match>> myMatches({required bool past}) async => _list(
      (await _send('GET', '/me/matches', query: {'scope': past ? 'past' : 'upcoming'}))['matches'], Match.fromJson);

  Future<Match> match(String id) async => _match(await _send('GET', '/matches/$id'));

  Future<Match> createMatch({
    required String slotId,
    required String format,
    String? skillLevel,
    String? description,
    bool campusOnly = false,
  }) async =>
      _match(await _send('POST', '/matches', body: {
        'slot_id': slotId,
        'format': format,
        'skill_level': skillLevel,
        'description': description,
        'is_campus_only': campusOnly,
      }));

  /// Join in [team] (A or B); without one, the server picks the team with more room.
  Future<Match> joinMatch(String id, {String? team}) async =>
      _match(await _send('POST', '/matches/$id/join', body: {'team': ?team}));

  /// Move to the other team of a match one is in.
  Future<Match> switchTeam(String id, String team) async =>
      _match(await _send('POST', '/matches/$id/team', body: {'team': team}));
  Future<Match> leaveMatch(String id) async => _match(await _send('POST', '/matches/$id/leave'));
  Future<Match> cancelMatch(String id) async => _match(await _send('POST', '/matches/$id/cancel'));

  Future<MatchRatings> ratings(String matchId) async =>
      MatchRatings.fromJson((await _send('GET', '/matches/$matchId/ratings'))['ratings']);

  /// Rate a match, with the ids of the players to honor and of those who didn't come.
  Future<void> rate(String matchId,
          {required int score, required Iterable<String> honors, required Iterable<String> noShows}) =>
      _send('PUT', '/matches/$matchId/ratings',
          body: {'match_score': score, 'honors': [...honors], 'no_shows': [...noShows]});

  // ---- Match chat ----
  /// The messages of a room ('all' or 'team'): the latest ones, or only those after message [after].
  Future<ChatPage> chat(String matchId, String room, {int? after}) async => ChatPage.fromJson(await _send(
      'GET', '/matches/$matchId/chat', query: {'room': room, 'after': after?.toString()}));

  Future<ChatMessage> sendChat(String matchId, String room, String body) async => ChatMessage.fromJson(
      (await _send('POST', '/matches/$matchId/chat', body: {'room': room, 'body': body}))['message']);

  // ---- Notifications ----
  Future<(List<AppNotification>, int)> notifications() async {
    final json = await _send('GET', '/notifications');
    return (_list(json['notifications'], AppNotification.fromJson), json['unread_count'] as int);
  }

  Future<void> readNotification(String id) => _send('POST', '/notifications/$id/read');
  Future<void> readAllNotifications() => _send('POST', '/notifications/read-all');

  // ---- Helpers ----
  static List<T> _list<T>(dynamic json, T Function(Map<String, dynamic>) fromJson) =>
      (json as List).map((e) => fromJson(e as Map<String, dynamic>)).toList();

  static Match _match(Map<String, dynamic> json) => Match.fromJson(json['match']);

  static (String, Profile) _tokenAndUser(Map<String, dynamic> json) =>
      (json['token'] as String, Profile.fromJson(json['user']));

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, String?> query = const {},
    Map<String, dynamic>? body,
  }) async {
    // Leave out filters that are not set
    final params = {for (final e in query.entries) if (e.value != null) e.key: e.value!};
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: params.isEmpty ? null : params);
    final request = http.Request(method, uri);
    final sentToken = token;
    if (sentToken != null) request.headers['Authorization'] = 'Bearer $sentToken';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await http.Response.fromStream(await _http.send(request)).timeout(const Duration(seconds: 20));
    } on http.ClientException {
      throw ApiException.network();
    } on TimeoutException {
      throw ApiException.network();
    }

    Map<String, dynamic> json = {};
    if (response.bodyBytes.isNotEmpty) {
      try {
        json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      } on FormatException {
        throw ApiException(response.statusCode, 'SERVER_ERROR');
      }
    }
    if (response.statusCode < 400) return json;

    final error = json['error'] as Map<String, dynamic>? ?? {};
    final code = error['code'] as String? ?? 'SERVER_ERROR';
    // A wrong password is also a 401, but must not log the user out
    final expired = response.statusCode == 401 && code != 'INVALID_CREDENTIALS';
    if (sentToken != null && sentToken == token && (expired || code == 'ACCOUNT_SUSPENDED')) onSessionExpired?.call();
    throw ApiException(
      response.statusCode,
      code,
      (error['fields'] as Map<String, dynamic>? ?? {}).map((k, v) => MapEntry(k, '$v')),
    );
  }
}
