import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import 'common.dart';
import 'venue_photo.dart';

/// The pitches in a row that scrolls sideways.
class HostSection extends StatefulWidget {
  const HostSection(this.venues, {super.key});
  final List<Venue> venues;

  @override
  State<HostSection> createState() => _HostSectionState();
}

class _HostSectionState extends State<HostSection> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _move(double by) => _scroll.animateTo(
        (_scroll.offset + by).clamp(0, _scroll.position.maxScrollExtent),
        duration: MediaQuery.disableAnimationsOf(context) ? const Duration(milliseconds: 1) : const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );

  @override
  Widget build(BuildContext context) {
    final phone = isPhone(context);
    final cardWidth = phone ? MediaQuery.sizeOf(context).width * 0.74 : 300.0;
    return Container(
      color: AppColors.night,
      padding: EdgeInsets.symmetric(vertical: phone ? 40 : 56),
      child: Content(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Semantics(header: true, child: Text(context.t('host_title'), style: display(phone ? 44 : 64))),
                const SizedBox(height: 10),
                Text(context.t('host_sub'), style: const TextStyle(color: AppColors.inkSoft)),
              ]),
            ),
            if (!phone)
              for (final (key, icon, by) in [
                ('previous', Icons.arrow_back, -cardWidth - 14),
                ('next', Icons.arrow_forward, cardWidth + 14),
              ])
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: IconButton.filled(
                    tooltip: context.t(key),
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.turfLight,
                      foregroundColor: AppColors.ink,
                      fixedSize: const Size(48, 48),
                    ),
                    onPressed: () => _move(by),
                    icon: Icon(icon),
                  ),
                ),
          ]),
          const SizedBox(height: 24),
          SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            child: Row(spacing: 14, children: [
              for (final v in widget.venues) SizedBox(width: cardWidth, height: cardWidth * 1.25, child: VenueCard(v)),
            ]),
          ),
        ]),
      ),
    );
  }
}
