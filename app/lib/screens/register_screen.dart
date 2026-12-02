import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../l10n/strings.dart';
import '../state/session.dart';
import '../util/validation.dart';
import '../widgets/common.dart';
import '../widgets/password_field.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, this.from});
  final String? from;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _district = TextEditingController();
  bool _accepted = false;
  bool _showPrivacyError = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _district]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final valid = _form.currentState!.validate();
    setState(() {
      _error = null;
      _showPrivacyError = !_accepted;
    });
    if (!valid || !_accepted) return;
    final district = _district.text.trim();
    await context.read<Session>().register(
          email: _email.text.trim(),
          password: _password.text,
          fullName: _name.text.trim(),
          district: district.isEmpty ? null : district,
        );
  }

  /// Name the field the server rejected, in case its rules are stricter than ours.
  void _showError(Object e) => setState(() {
        final field = e is ApiException && e.fields.isNotEmpty ? 'invalid_${e.fields.keys.first}' : null;
        _error = field != null && strings.containsKey(field) ? context.t(field) : context.errorText(e);
      });

  String? _text(String? key) => key == null ? null : context.t(key);

  @override
  Widget build(BuildContext context) => PageBody(maxWidth: 440, children: [
        const SizedBox(height: 16),
        PageTitle(context.t('register_title')),
        Section(children: [
          Form(
            key: _form,
            child: AutofillGroup(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                TextFormField(
                  controller: _name,
                  decoration: InputDecoration(labelText: context.t('full_name')),
                  autofillHints: const [AutofillHints.name],
                  textInputAction: TextInputAction.next,
                  validator: (v) => _text(checkName(v)),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _email,
                  decoration: InputDecoration(labelText: context.t('email')),
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  validator: (v) => _text(checkEmail(v)),
                ),
                const SizedBox(height: 16),
                PasswordField(
                  controller: _password,
                  label: context.t('password'),
                  helper: context.t('password_hint'),
                  isNew: true,
                  validator: (v) => _text(checkPassword(v)),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _district,
                  maxLength: 100,
                  decoration: InputDecoration(
                    labelText: '${context.t('district')} (${context.t('optional')})',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  value: _accepted,
                  onChanged: (v) => setState(() {
                    _accepted = v!;
                    if (_accepted) _showPrivacyError = false;
                  }),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.t('accept_privacy')),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(onPressed: () => showPrivacyNotice(context), child: Text(context.t('read_privacy'))),
                ),
                const SizedBox(height: 8),
                FormErrorText(_showPrivacyError ? context.t('invalid_privacy') : _error),
                ActionButton(label: context.t('register'), onPressed: _submit, onError: _showError),
              ]),
            ),
          ),
        ]),
        TextButton(
          onPressed: () => context
              .go(Uri(path: '/login', queryParameters: widget.from == null ? null : {'from': widget.from!}).toString()),
          child: Text(context.t('have_account')),
        ),
      ]);
}

void showPrivacyNotice(BuildContext context) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.t('privacy_title')),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(child: Text(context.t('privacy_body'))),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('close')))],
      ),
    );
