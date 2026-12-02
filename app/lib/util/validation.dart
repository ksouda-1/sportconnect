// Form checks that mirror backend/src/validation.js. Each returns a translation key, or null when valid.

final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

String? checkEmail(String? v) => _email.hasMatch((v ?? '').trim()) ? null : 'invalid_email';

String? checkPassword(String? v) {
  final p = v ?? '';
  if (p.length < 8) return 'invalid_password_length';
  if (!RegExp(r'\d').hasMatch(p)) return 'invalid_password_digit';
  if (!RegExp(r'[^A-Za-z0-9]').hasMatch(p)) return 'invalid_password_special';
  return null;
}

String? checkName(String? v) {
  final n = (v ?? '').trim();
  return n.isEmpty || n.length > 100 ? 'invalid_full_name' : null;
}

String? checkEduEmail(String? v) {
  final e = (v ?? '').trim().toLowerCase();
  return checkEmail(e) == null && e.endsWith('.edu.tr') ? null : 'invalid_edu_email';
}
