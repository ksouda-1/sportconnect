import 'dart:math' show pi;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../util/format.dart';
import 'app_shell.dart';
import 'common.dart';

/// The venue's photo, or a drawn pitch when there is none (or it fails to load).
/// Fills the space it is given.
class VenuePhoto extends StatelessWidget {
  const VenuePhoto(this.url, {super.key, this.alignment = Alignment.center});
  final String? url;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    const drawing = ExcludeSemantics(child: CustomPaint(painter: PitchPainter(), child: SizedBox.expand()));
    if (url == null) return drawing;
    return Image.network(
      url!,
      fit: BoxFit.cover,
      alignment: alignment,
      width: double.infinity,
      height: double.infinity,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => drawing,
      frameBuilder: (_, child, frame, _) =>
          frame == null ? const ColoredBox(color: AppColors.turfLight, child: SizedBox.expand()) : child,
    );
  }
}

/// The top of a page: a photo across the full width with the site header and [child] on it.
class PhotoBand extends StatelessWidget {
  const PhotoBand({
    super.key,
    required this.url,
    required this.child,
    this.credit,
    this.minHeight = 0,
    this.fadeTo = AppColors.night,
  });
  final String? url;
  final Widget child;

  /// Who took the photo.
  final String? credit;
  final double minHeight;

  /// The color the photo ends in at the bottom.
  final Color fadeTo;

  @override
  Widget build(BuildContext context) {
    Widget shade(Alignment from, Alignment to, List<(Color, double)> stops) => Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: from,
                end: to,
                colors: [for (final (color, _) in stops) color],
                stops: [for (final (_, stop) in stops) stop],
              ),
            ),
          ),
        );
    const night = AppColors.night;
    final clear = night.withValues(alpha: 0);
    return Stack(alignment: Alignment.bottomLeft, children: [
      Positioned.fill(child: VenuePhoto(url, alignment: const Alignment(0, -0.3))),
      // Dark behind the text at the bottom and left, and behind the header
      shade(Alignment.bottomCenter, Alignment.topCenter,
          [(fadeTo, 0), (fadeTo.withValues(alpha: 0.8), 0.24), (fadeTo.withValues(alpha: 0), 0.65)]),
      shade(Alignment.centerLeft, Alignment.centerRight, [(night.withValues(alpha: 0.85), 0), (clear, 0.65)]),
      shade(Alignment.topCenter, Alignment.bottomCenter, [(night.withValues(alpha: 0.8), 0), (clear, 0.3)]),
      ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SiteHeader(),
            Content(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  child,
                  if (url != null && credit != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      context.t('photo_credit', {'name': credit!}),
                      style: const TextStyle(fontSize: 13, color: AppColors.inkSoft),
                    ),
                  ],
                ]),
              ),
            ),
          ],
        ),
      ),
    ]);
  }
}

/// A pitch to choose: its photo with the name, district and price on it. Fills the space it is given.
class VenueCard extends StatelessWidget {
  const VenueCard(this.venue, {super.key});
  final Venue venue;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(fit: StackFit.expand, children: [
          VenuePhoto(venue.photoUrl),
          Align(
            alignment: Alignment.bottomLeft,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(18, 72, 18, 16),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Color(0xF206140E), Color(0xE606140E), Color(0x0006140E)],
                  stops: [0, 0.45, 1],
                ),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(venue.name, style: display(32), maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Text('${venue.district}, ${venue.formats.join(', ')}', style: const TextStyle(color: Color(0xFFD5E5DB))),
                Text(context.venuePrice(venue), style: const TextStyle(color: Color(0xFFD5E5DB))),
              ]),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: Semantics(
              button: true,
              label: venue.name,
              child: InkWell(
                hoverColor: AppColors.ink.withValues(alpha: 0.08),
                onTap: () => context.go('/venues/${venue.id}'),
              ),
            ),
          ),
        ]),
      );
}

/// A striped pitch seen from above, with the goals on the short sides.
class PitchPainter extends CustomPainter {
  const PitchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final upright = size.height > size.width;
    if (upright) {
      canvas.translate(size.width, 0);
      canvas.rotate(pi / 2);
      size = size.flipped;
    }
    const stripes = 12;
    final w = size.width / stripes;
    for (var i = 0; i < stripes; i++) {
      canvas.drawRect(
        Rect.fromLTWH(i * w, 0, w + 1, size.height),
        Paint()..color = i.isEven ? AppColors.grass : AppColors.grassDark,
      );
    }
    final line = Paint()
      ..color = AppColors.ink.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    final field = (Offset.zero & size).deflate(size.shortestSide * 0.035);
    final box = Size(field.width * (upright ? 0.15 : 0.125), field.height * 0.48);
    canvas.drawRect(field, line);
    canvas.drawLine(field.topCenter, field.bottomCenter, line);
    canvas.drawCircle(field.center, field.height * 0.14, line);
    canvas.drawRect(Rect.fromLTWH(field.left, field.center.dy - box.height / 2, box.width, box.height), line);
    canvas.drawRect(Rect.fromLTWH(field.right - box.width, field.center.dy - box.height / 2, box.width, box.height), line);
  }

  @override
  bool shouldRepaint(PitchPainter oldDelegate) => false;
}
