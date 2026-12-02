import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../l10n/strings.dart';
import '../state/session.dart';
import '../theme.dart';
import '../util/download.dart';
import '../util/validation.dart';
import '../widgets/common.dart';
import '../widgets/password_field.dart';
import 'player_screen.dart';
import 'register_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _editing = false;

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final user = session.user;
    // Just logged out: the router is about to leave this page
    if (user == null) return const SizedBox.shrink();

    final about = [
      Section(children: [
        if (_editing)
          _EditForm(user, onDone: () => setState(() => _editing = false))
        else ...[
          ProfileSummary(user),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: () => setState(() => _editing = true), child: Text(context.t('edit_profile'))),
        ],
      ]),
    ];
    final account = [
      if (user.campus == null) Section(title: context.t('campus_title'), children: const [_VerifyForm()]),
      Section(title: context.t('my_data'), children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(onPressed: () => showPrivacyNotice(context), child: Text(context.t('read_privacy'))),
        ),
        const SizedBox(height: 8),
        ActionButton(
          label: context.t('export_data'),
          kind: ButtonKind.outlined,
          onPressed: () async {
            downloadText('sportconnect-my-data.json', await session.api.exportMe());
            if (context.mounted) showMessage(context, context.t('export_done'));
          },
        ),
        const SizedBox(height: 12),
        ActionButton(
          label: context.t('delete_account'),
          kind: ButtonKind.danger,
          // The dialog asks for the password and deletes the account
          confirm: () async =>
              await showDialog<bool>(context: context, builder: (_) => _DeleteDialog(session)) ?? false,
          onPressed: () async {
            showMessage(context, context.t('deleted_done'));
            _leave(context, session);
          },
        ),
      ]),
      OutlinedButton(onPressed: () => _leave(context, session), child: Text(context.t('log_out'))),
    ];
    Widget column(List<Widget> children) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
    return PageBody(maxWidth: 1000, children: [
      PageTitle(context.t('nav_profile')),
      if (isPhone(context))
        column([...about, ...account])
      else
        Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 24, children: [
          Expanded(child: column(about)),
          Expanded(child: column(account)),
        ]),
    ]);
  }

  /// Go to a public page first, so the router doesn't send us to the login page with a way back to this profile.
  void _leave(BuildContext context, Session session) {
    context.go('/matches');
    WidgetsBinding.instance.addPostFrameCallback((_) => session.logout());
  }
}

class _EditForm extends StatefulWidget {
  const _EditForm(this.user, {required this.onDone});
  final Profile user;
  final VoidCallback onDone;

  @override
  State<_EditForm> createState() => _EditFormState();
}

class _EditFormState extends State<_EditForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.user.fullName);
  late final _district = TextEditingController(text: widget.user.district);
  late String? _position = widget.user.position;
  late String? _skill = widget.user.skillLevel;

  @override
  void dispose() {
    _name.dispose();
    _district.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final session = context.read<Session>();
    final district = _district.text.trim();
    final updated = await session.api.updateMe({
      'full_name': _name.text.trim(),
      'district': district.isEmpty ? null : district,
      'position': _position,
      'skill_level': _skill,
    });
    if (mounted) {
      showMessage(context, context.t('profile_saved'));
      widget.onDone();
    }
    session.setUser(updated);
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextFormField(
            controller: _name,
            decoration: InputDecoration(labelText: context.t('full_name')),
            validator: (v) {
              final problem = checkName(v);
              return problem == null ? null : context.t(problem);
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _district,
            maxLength: 100,
            decoration: InputDecoration(labelText: context.t('district'), counterText: ''),
          ),
          const SizedBox(height: 16),
          ChoiceField(
            label: context.t('position'),
            anyLabel: context.t('not_set'),
            value: _position,
            options: {for (final p in positions) p: context.t('position_$p')},
            onChanged: (v) => setState(() => _position = v),
          ),
          const SizedBox(height: 16),
          ChoiceField(
            label: context.t('skill'),
            anyLabel: context.t('not_set'),
            value: _skill,
            options: {for (final s in skillLevels) s: context.t('skill_$s')},
            onChanged: (v) => setState(() => _skill = v),
          ),
          const SizedBox(height: 20),
          ActionButton(label: context.t('save'), onPressed: _save),
          const SizedBox(height: 8),
          TextButton(onPressed: widget.onDone, child: Text(context.t('cancel_action'))),
        ]),
      );
}

/// Ask for a link to the university address, then check whether it was opened.
class _VerifyForm extends StatefulWidget {
  const _VerifyForm();

  @override
  State<_VerifyForm> createState() => _VerifyFormState();
}

class _VerifyFormState extends State<_VerifyForm> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  String? _sentTo;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    final address = _email.text.trim();
    await context.read<Session>().api.requestVerification(address);
    if (mounted) setState(() => _sentTo = address);
  }

  /// Once verified, the profile has a campus and this whole form disappears.
  Future<void> _check() async {
    setState(() => _error = null);
    final session = context.read<Session>();
    await session.refreshUser();
    if (mounted && session.user?.campus == null) setState(() => _error = context.t('not_verified_yet'));
  }

  void _showError(Object e) => setState(() => _error = context.errorText(e));

  @override
  Widget build(BuildContext context) {
    if (_sentTo != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.t('link_sent', {'email': _sentTo!})),
        const SizedBox(height: 16),
        FormErrorText(_error),
        ActionButton(label: context.t('check_verified'), onPressed: _check, onError: _showError),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => setState(() => _sentTo = _error = null),
          child: Text(context.t('other_address')),
        ),
      ]);
    }
    return Form(
      key: _form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.t('campus_explain')),
        const SizedBox(height: 16),
        TextFormField(
          controller: _email,
          decoration: InputDecoration(labelText: context.t('edu_email'), hintText: 'ad.soyad@ogr.altinbas.edu.tr'),
          keyboardType: TextInputType.emailAddress,
          validator: (v) {
            final problem = checkEduEmail(v);
            return problem == null ? null : context.t(problem);
          },
        ),
        const SizedBox(height: 16),
        FormErrorText(_error),
        ActionButton(label: context.t('send_link'), onPressed: _send, onError: _showError),
      ]),
    );
  }
}

class _DeleteDialog extends StatefulWidget {
  const _DeleteDialog(this.session);
  final Session session;

  @override
  State<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends State<_DeleteDialog> {
  final _password = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(context.t('delete_question')),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(context.t('delete_text')),
              const SizedBox(height: 16),
              PasswordField(controller: _password, label: context.t('password')),
              const SizedBox(height: 12),
              FormErrorText(_error),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.t('cancel_action'))),
          ActionButton(
            label: context.t('delete_account'),
            kind: ButtonKind.danger,
            onPressed: () async {
              await widget.session.api.deleteMe(_password.text);
              if (context.mounted) Navigator.pop(context, true);
            },
            onError: (e) => setState(() => _error = e is ApiException && e.code == 'INVALID_CREDENTIALS'
                ? context.t('err_wrong_password')
                : context.errorText(e)),
          ),
        ],
      );
}
