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
import '../widgets/day_strip.dart';
import '../widgets/venue_photo.dart';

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
    return AsyncView<Venue>(
      load: () => session.api.venue(widget.id),
      around: (child) => PageBody(children: [child]),
      builder: (context, venue) {
        final phone = isPhone(context);
        final hours = _hours(venue, session);
        final facts = _facts(venue);
        return SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PhotoBand(
              url: venue.photoUrl,
              credit: venue.photoCredit,
              minHeight: phone ? 340 : 460,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Semantics(header: true, child: Text(venue.name, style: display(phone ? 52 : 88))),
                const SizedBox(height: 10),
                Text(
                  [
                    context.t('fixture_line', {'format': venue.formats.join(', '), 'district': venue.district}),
                    if (venue.pitchType != null) context.pitchType(venue.pitchType!),
                  ].join('. '),
                  style: TextStyle(fontSize: phone ? 17 : 20),
                ),
              ]),
            ),
            Content(
              child: Padding(
                padding: EdgeInsets.only(top: phone ? 28 : 40, bottom: 64),
                child: MediaQuery.sizeOf(context).width < 1000
                    ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [hours, const SizedBox(height: 40), facts])
                    : Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 48, children: [
                        Expanded(child: hours),
                        SizedBox(width: 320, child: facts),
                      ]),
              ),
            ),
          ]),
        );
      },
    );
  }

  Widget _hours(Venue venue, Session session) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(header: true, child: Text(context.t('pick_slot'), style: display(isPhone(context) ? 36 : 44))),
        const SizedBox(height: 16),
        DayStrip(days: nextDays(), selected: _day, onSelected: (d) => setState(() => _day = d!)),
        const SizedBox(height: 20),
        AsyncView<List<Slot>>(
          loadKey: _day,
          reloadOn: session.matchesChanged,
          load: () => session.api.slots(venue.id, apiDate(_day)),
          builder: (context, all) {
            final slots = [for (final s in all) if (s.status != 'past') s];
            if (slots.isEmpty) return EmptyState(context.t('no_slots'), icon: Icons.schedule);
            return LayoutBuilder(builder: (context, box) {
              final columns = (box.maxWidth / 130).floor().clamp(2, 6);
              final width = (box.maxWidth - 8 * (columns - 1)) / columns;
              return Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in slots)
                  SizedBox(
                    width: width,
                    child: _SlotTile(
                      s,
                      onTap: switch (s.status) {
                        'open' => () => _pick(venue, s),
                        'booked' when s.matchId != null => () => context.go('/matches/${s.matchId}'),
                        _ => null,
                      },
                    ),
                  ),
              ]);
            });
          },
        ),
      ]);

  Widget _facts(Venue venue) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Fact(context.t('price_title'), [Text(context.venuePrice(venue))]),
        Fact(context.t('address'), [SelectableText(venue.address ?? venue.district)]),
        if (venue.phone != null) Fact(context.t('phone_label'), [SelectableText(venue.phone!)]),
        Fact(context.t('open_hours'), [Text('${_hour(venue.openHour)}–${_hour(venue.closeHour)}')]),
        Text(context.t('venue_demo'), style: const TextStyle(fontSize: 15, color: AppColors.inkSoft)),
      ]);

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
    return Material(
      color: free ? AppColors.turfLight : AppColors.night,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: free ? const BorderSide(color: Color(0xFF6F9A85)) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        hoverColor: AppColors.line,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(children: [
            Text(context.time(slot.start), style: display(36, color: free ? AppColors.ink : AppColors.inkSoft)),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(fontSize: 15, height: 1.2, color: free ? AppColors.ink : AppColors.inkSoft),
            ),
          ]),
        ),
      ),
    );
  }
}
