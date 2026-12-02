import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../l10n/strings.dart';
import '../state/session.dart';
import '../util/format.dart';
import 'common.dart';

/// The form to host a match on a free hour. Closes with the new match, or null when dismissed.
class CreateMatchDialog extends StatefulWidget {
  const CreateMatchDialog({super.key, required this.venue, required this.slot, required this.session});
  final Venue venue;
  final Slot slot;
  final Session session;

  @override
  State<CreateMatchDialog> createState() => _CreateMatchDialogState();
}

class _CreateMatchDialogState extends State<CreateMatchDialog> {
  late String _format = widget.venue.formats.first;
  String? _skill;
  bool _campusOnly = false;
  final _description = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    final description = _description.text.trim();
    final match = await widget.session.api.createMatch(
      slotId: widget.slot.id,
      format: _format,
      skillLevel: _skill,
      description: description.isEmpty ? null : description,
      campusOnly: _campusOnly,
    );
    if (mounted) Navigator.pop(context, match);
  }

  @override
  Widget build(BuildContext context) {
    final (min, max) = formatCapacity[_format]!;
    final campus = widget.session.user?.campus;
    final slot = widget.slot;
    return AlertDialog(
      title: Text(context.t('create_title')),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.venue.name, style: Theme.of(context).textTheme.titleMedium),
            Text('${context.day(slot.start)}, ${context.timeRange(slot.start, slot.end)} · ${context.lira(slot.price)}'),
            const SizedBox(height: 20),
            SegmentedButton<String>(
              segments: [for (final f in widget.venue.formats) ButtonSegment(value: f, label: Text(f))],
              selected: {_format},
              onSelectionChanged: (s) => setState(() => _format = s.first),
            ),
            const SizedBox(height: 8),
            Text(context.t('create_capacity', {'min': min, 'max': max})),
            const SizedBox(height: 20),
            ChoiceField(
              label: context.t('skill'),
              anyLabel: context.t('skill_any'),
              value: _skill,
              options: {for (final s in skillLevels) s: context.t('skill_$s')},
              onChanged: (v) => setState(() => _skill = v),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _description,
              maxLength: 500,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: '${context.t('create_description')} (${context.t('optional')})',
                alignLabelWithHint: true,
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.t('create_campus')),
              subtitle: Text(campus?.name ?? context.t('create_campus_locked')),
              value: _campusOnly,
              onChanged: campus == null ? null : (v) => setState(() => _campusOnly = v),
            ),
            if (_error != null) const SizedBox(height: 12),
            FormErrorText(_error),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('cancel_action'))),
        ActionButton(
          label: context.t('create_submit'),
          onPressed: _submit,
          onError: (e) => setState(() => _error = context.errorText(e)),
        ),
      ],
    );
  }
}
