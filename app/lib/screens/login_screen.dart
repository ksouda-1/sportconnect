import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../state/session.dart';
import '../util/validation.dart';
import '../widgets/common.dart';
import '../widgets/password_field.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.from});

  /// Where to go after logging in. The router handles that (see app.dart).
  final String? from;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _button = GlobalKey<ActionButtonState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    await context.read<Session>().login(_email.text.trim(), _password.text);
  }

  @override
  Widget build(BuildContext context) => PageBody(maxWidth: 460, children: [
        PageTitle(context.t('login_title')),
        Section(children: [
          Form(
            key: _form,
            child: AutofillGroup(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
                  onSubmitted: () => _button.currentState!.press(),
                  validator: (v) => v!.isEmpty ? context.t('password_required') : null,
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    // Passed along in memory, not in the address, so the email doesn't end up in the browser history
                    onPressed: () => context.go('/forgot-password',
                        extra: checkEmail(_email.text) == null ? _email.text.trim() : null),
                    child: Text(context.t('forgot_password')),
                  ),
                ),
                const SizedBox(height: 8),
                FormErrorText(_error),
                ActionButton(
                  key: _button,
                  label: context.t('log_in'),
                  onPressed: _submit,
                  onError: (e) => setState(() => _error = context.errorText(e)),
                ),
              ]),
            ),
          ),
        ]),
        TextButton(
          onPressed: () => context.go(
              Uri(path: '/register', queryParameters: widget.from == null ? null : {'from': widget.from!}).toString()),
          child: Text(context.t('no_account')),
        ),
      ]);

  String? _text(String? key) => key == null ? null : context.t(key);
}
