import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';

/// A password input with a button to show what was typed.
class PasswordField extends StatefulWidget {
  const PasswordField({super.key, required this.controller, required this.label, this.helper, this.validator, this.onSubmitted, this.isNew = false});

  final TextEditingController controller;
  final String label;
  final String? helper;
  final FormFieldValidator<String>? validator;

  /// Runs when the user presses Enter.
  final VoidCallback? onSubmitted;

  /// Lets password managers suggest a new password.
  final bool isNew;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: widget.controller,
        obscureText: _hidden,
        autofillHints: [widget.isNew ? AutofillHints.newPassword : AutofillHints.password],
        validator: widget.validator,
        onFieldSubmitted: widget.onSubmitted == null ? null : (_) => widget.onSubmitted!(),
        decoration: InputDecoration(
          labelText: widget.label,
          helperText: widget.helper,
          suffixIcon: IconButton(
            tooltip: context.t(_hidden ? 'show_password' : 'hide_password'),
            onPressed: () => setState(() => _hidden = !_hidden),
            icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
          ),
        ),
      );
}
