import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../app.dart';
import '../l10n/strings.dart';
import '../state/session.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/create_match_dialog.dart';

/// A venue with its hours for one day. Picking a free hour opens the form to host a match.
class VenueDetailScreen extends StatefulWidget {
  const VenueDetailScreen({super.key, required this.id});
  final String id;

  @override
  State<VenueDetailScreen> createState() => _VenueDetailScreenState();
}

class _VenueDetailScreenState extends State<VenueDetailScreen> {
  late DateTime _day = nextDays().first;

  Future<void> _pick(Venue venue, Slot slot) async {
    final session = context.read<Session>();
    if (!session.isLoggedIn) {
      context.go(loginPath('/venues/${venue.id}'));
      return;
    }
    final match = await showDialog<Match>(
      context: context,
      builder: (_) => CreateMatchDialog(venue: venue, slot: slot, session: session),
    );
    if (!mounted) return;
    // Also after closing the form: the hour may have been taken in the meantime
    session.matchesChanged.value++;
    if (match != null) {
      showMessage(context, context.t('created_done'));
      context.go('/matches/${match.id}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.read<Session>();
    final text = Theme.of(context).textTheme;
    return PageBody(backTo: '/venues', children: [
      AsyncView<Venue>(
        load: () => session.api.venue(widget.id),
        builder: (context, venue) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Section(children: [
            Semantics(header: true, child: Text(venue.name, style: text.headlineMedium)),
            const SizedBox(height: 8),
            Text(venue.address ?? venue.district),
            if (venue.pitchType != null) Text(context.pitchType(venue.pitchType!)),
            Text(context.t('open_hours', {'from': _hour(venue.openHour), 'to': _hour(venue.closeHour)})),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final f in venue.formats) Tag(f),
              Tag(context.t('per_hour', {'price': context.lira(venue.pricePerHour)})),
            ]),
          ]),
          const SizedBox(height: 8),
          Semantics(header: true, child: Text(context.t('pick_slot'), style: text.titleLarge)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final d in nextDays())
              ChoiceChip(
                label: Text(context.dayLabel(d)),
                selected: d == _day,
                showCheckmark: false,
                selectedColor: AppColors.pitch,
                labelStyle: TextStyle(color: d == _day ? Colors.white : AppColors.ink),
                onSelected: (_) => setState(() => _day = d),
              ),
          ]),
          const SizedBox(height: 16),
          AsyncView<List<Slot>>(
            loadKey: _day,
            reloadOn: session.matchesChanged,
            load: () => session.api.slots(venue.id, apiDate(_day)),
            builder: (context, all) {
              final slots = [for (final s in all) if (s.status != 'past') s];
              if (slots.isEmpty) return EmptyState(context.t('no_slots'), icon: Icons.schedule);
              return Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in slots)
                  _SlotTile(
                    s,
                    onTap: switch (s.status) {
                      'open' => () => _pick(venue, s),
                      'booked' when s.matchId != null => () => context.go('/matches/${s.matchId}'),
                      _ => null,
                    },
                  ),
              ]);
            },
          ),
        ]),
      ),
    ]);
  }

  static String _hour(int h) => '${'$h'.padLeft(2, '0')}:00';
}

class _SlotTile extends StatelessWidget {
  const _SlotTile(this.slot, {required this.onTap});
  final Slot slot;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final free = slot.status == 'open';
    final label = switch (slot.status) {
      'open' => context.t('slot_open'),
      'booked' when slot.matchId != null =>
        context.t('slot_booked', {'n': slot.playerCount ?? 0, 'max': slot.maxPlayers ?? 0}),
      _ => context.t('slot_maintenance'),
    };
    return SizedBox(
      width: 108,
      child: Material(
        color: free ? Colors.white : const Color(0xFFE6ECE6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: free ? AppColors.turf : AppColors.line, width: free ? 1.5 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(children: [
              Text(
                context.time(slot.start),
                style: TextStyle(
                  fontFamily: condensed,
                  fontWeight: FontWeight.w700,
                  fontSize: 22,
                  color: free ? AppColors.pitch : AppColors.inkSoft,
                ),
              ),
              Text(label, style: const TextStyle(fontSize: 13, color: AppColors.inkSoft)),
            ]),
          ),
        ),
      ),
    );
  }
}
