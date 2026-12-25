import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';
import '../api/models.dart';

enum SessionStatus { loading, ready, offline }

/// App-wide state: who is logged in, the chosen language and the unread count.
/// Screens read it with `context.watch<Session>()` and rebuild when it changes.
class Session extends ChangeNotifier {
  Session(this.api, this._prefs) {
    api.onSessionExpired = logout;
    final saved = _prefs.getString(_localeKey);
    if (saved != null) locale = Locale(saved);
  }

  static const _tokenKey = 'token';
  static const _localeKey = 'locale';

  final ApiClient api;
  final SharedPreferences _prefs;

  SessionStatus status = SessionStatus.loading;
  Profile? user;
  int unreadCount = 0;

  /// The invitation to rate a match that just ended. The frame around the pages turns it into a pop-up.
  AppNotification? matchDone;

  /// null means: use the browser's language.
  Locale? locale;

  /// Goes off when a match was created, joined, left or cancelled, so open lists reload.
  final matchesChanged = ValueNotifier(0);

  bool get isLoggedIn => user != null;

  /// Restore the saved login when the app starts.
  Future<void> start() async {
    status = SessionStatus.loading;
    notifyListeners();
    api.token = _prefs.getString(_tokenKey);
    if (api.token != null) {
      try {
        user = await api.me();
      } on ApiException catch (e) {
        // An expired token was already cleared by onSessionExpired. Anything else: keep it and let the user retry.
        if (api.token != null && e.code != 'INVALID_TOKEN') {
          status = SessionStatus.offline;
          notifyListeners();
          return;
        }
      }
    }
    status = SessionStatus.ready;
    notifyListeners();
    await refreshUnread();
  }

  Future<void> login(String email, String password) async => _enter(await api.login(email, password));

  Future<void> register({
    required String email,
    required String password,
    required String fullName,
    String? district,
  }) async =>
      _enter(await api.register(email: email, password: password, fullName: fullName, district: district));

  /// Sets the new password from an emailed link and logs in with it.
  Future<void> resetPassword(String token, String password) async => _enter(await api.resetPassword(token, password));

  Future<void> _enter((String, Profile) result) async {
    api.token = result.$1;
    user = result.$2;
    await _prefs.setString(_tokenKey, result.$1);
    notifyListeners();
    await refreshUnread();
  }

  /// Logging out means forgetting the token; the server keeps no session.
  void logout() {
    api.token = null;
    user = null;
    unreadCount = 0;
    matchDone = null;
    _prefs.remove(_tokenKey);
    notifyListeners();
  }

  void setUser(Profile updated) {
    user = updated;
    notifyListeners();
  }

  Future<void> refreshUser() async => setUser(await api.me());

  void setUnread(int count) {
    if (count == unreadCount) return;
    unreadCount = count;
    notifyListeners();
  }

  Future<void> refreshUnread() async {
    if (!isLoggedIn) return;
    try {
      final (list, unread) = await api.notifications();
      if (!isLoggedIn) return;
      setUnread(unread);
      matchDone = list.where((n) => n.type == 'ratings_open' && !n.isRead).firstOrNull;
      if (matchDone != null) notifyListeners();
    } on ApiException {
      // Only a badge: try again next time
    }
  }

  /// Don't ask again about [matchDone]. It stays in the notifications.
  Future<void> closeMatchDone(AppNotification n) async {
    if (matchDone?.id == n.id) matchDone = null;
    try {
      await api.readNotification(n.id);
    } on ApiException {
      // It comes back later
    }
    await refreshUnread();
  }

  /// Keep the bell up to date while the app is open.
  void startPolling() => Timer.periodic(const Duration(seconds: 30), (_) => refreshUnread());

  void setLocale(Locale value) {
    locale = value;
    _prefs.setString(_localeKey, value.languageCode);
    notifyListeners();
  }
}
