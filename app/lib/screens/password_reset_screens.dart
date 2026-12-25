import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../l10n/strings.dart';
import '../state/session.dart';
import '../util/validation.dart';
import '../widgets/common.dart';
import '../widgets/password_field.dart';

/// "Forgot my password": asks for the email address and sends a reset link to it.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.email});

  /// Filled in from the login form, so the user doesn't type it twice.
  final String? email;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _button = GlobalKey<ActionButtonState>();
  late final _email = TextEditingController(text: widget.email);
  String? _error;
  String? _sentTo;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    final email = _email.text.trim();
    await context.read<Session>().api.forgotPassword(email);
    if (mounted) setState(() => _sentTo = email);
  }

  @override
  Widget build(BuildContext context) => PageBody(maxWidth: 460, children: [
        PageTitle(context.t('forgot_title')),
        Section(children: [
          if (_sentTo != null) ...[
            Semantics(
              liveRegion: true,
              child: Text(context.t('forgot_sent', {'email': _sentTo!}), style: Theme.of(context).textTheme.bodyLarge),
            ),
            const SizedBox(height: 8),
            Text(context.t('forgot_sent_hint')),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(onPressed: () => setState(() => _sentTo = null), child: Text(context.t('forgot_again'))),
            ),
          ] else
            Form(
              key: _form,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(context.t('forgot_text')),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _email,
                  decoration: InputDecoration(labelText: context.t('email')),
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  onFieldSubmitted: (_) => _button.currentState!.press(),
                  validator: (v) => checkEmail(v) == null ? null : context.t(checkEmail(v)!),
                ),
                const SizedBox(height: 16),
                FormErrorText(_error),
                ActionButton(
                  key: _button,
                  label: context.t('forgot_send'),
                  onPressed: _submit,
                  onError: (e) => setState(() => _error = context.errorText(e)),
                ),
              ]),
            ),
        ]),
        TextButton(onPressed: () => context.go('/login'), child: Text(context.t('back_to_login'))),
      ]);
}

/// Opened from the link in the email: choose a new password. Logs the user in when it works.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key, this.token});

  final String? token;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _button = GlobalKey<ActionButtonState>();
  final _password = TextEditingController();
  final _repeat = TextEditingController();
  String? _error;

  /// The link can't be used any more: offer a new one instead of the form.
  bool _linkDead = false;

  @override
  void dispose() {
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    final session = context.read<Session>();
    final router = GoRouter.of(context);
    final done = context.t('reset_done');
    await session.resetPassword(widget.token!, _password.text);
    router.go('/matches');
    if (mounted) showMessage(context, done);
  }

  void _onError(Object e) => setState(() {
        _error = context.errorText(e);
        _linkDead = e is ApiException && e.code.startsWith('RESET_LINK_');
      });

  @override
  Widget build(BuildContext context) {
    final noToken = widget.token == null || widget.token!.isEmpty;
    return PageBody(maxWidth: 460, children: [
      PageTitle(context.t('reset_title')),
      Section(children: [
        if (noToken || _linkDead) ...[
          FormErrorText(noToken ? context.t('err_RESET_LINK_INVALID') : _error),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(onPressed: () => context.go('/forgot-password'), child: Text(context.t('reset_new_link'))),
          ),
        ] else
          Form(
            key: _form,
            child: AutofillGroup(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                PasswordField(
                  controller: _password,
                  label: context.t('new_password'),
                  helper: context.t('password_hint'),
                  isNew: true,
                  validator: (v) => checkPassword(v) == null ? null : context.t(checkPassword(v)!),
                ),
                const SizedBox(height: 16),
                PasswordField(
                  controller: _repeat,
                  label: context.t('repeat_password'),
                  isNew: true,
                  onSubmitted: () => _button.currentState!.press(),
                  validator: (v) => v == _password.text ? null : context.t('passwords_differ'),
                ),
                const SizedBox(height: 16),
                FormErrorText(_error),
                ActionButton(key: _button, label: context.t('reset_save'), onPressed: _submit, onError: _onError),
              ]),
            ),
          ),
      ]),
    ]);
  }
}
