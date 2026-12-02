import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Someone else's shirt, your own, or an empty place.
enum ShirtKind { taken, mine, free }

/// Every place in a match is a football shirt.
class Shirt extends StatelessWidget {
  const Shirt(this.kind, {super.key, required this.width, this.text = ''});
  final ShirtKind kind;
  final double width;

  /// Initials on the front.
  final String text;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        height: width * 22 / 26,
        child: CustomPaint(
          painter: _ShirtPainter(kind),
          child: text.isEmpty
              ? null
              : Center(
                  child: Padding(
                    padding: EdgeInsets.only(top: width * 0.06),
                    child: Text(
                      text,
                      textScaler: TextScaler.noScaling,
                      style: display(width * 0.38, color: kind == ShirtKind.free ? AppColors.ink : AppColors.night),
                    ),
                  ),
                ),
        ),
      );
}

class _ShirtPainter extends CustomPainter {
  const _ShirtPainter(this.kind);
  final ShirtKind kind;

  // Drawn in a box of 26 × 22, starting at x = -1
  static final _outline = Path()
    ..moveTo(8, 1)
    ..lineTo(3, 3)
    ..lineTo(0.6, 8.2)
    ..lineTo(4.3, 10)
    ..lineTo(5.2, 8.6)
    ..lineTo(5.2, 21)
    ..lineTo(18.8, 21)
    ..lineTo(18.8, 8.6)
    ..lineTo(19.7, 10)
    ..lineTo(23.4, 8.2)
    ..lineTo(21, 3)
    ..lineTo(16, 1)
    ..cubicTo(15, 3.4, 9, 3.4, 8, 1)
    ..close();

  static final Path _dashes = () {
    final path = Path();
    for (final part in _outline.computeMetrics()) {
      for (var at = 0.0; at < part.length; at += 3.8) {
        path.addPath(part.extractPath(at, at + 2.2), Offset.zero);
      }
    }
    return path;
  }();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 26);
    canvas.translate(1, 0);
    final free = kind == ShirtKind.free;
    final color = kind == ShirtKind.mine ? AppColors.bib : AppColors.ink;
    canvas.drawPath(_outline, Paint()..color = free ? AppColors.night.withValues(alpha: 0.35) : color);
    canvas.drawPath(
      free ? _dashes : _outline,
      Paint()
        ..color = free ? const Color(0xFF8FB3A1) : color
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(_ShirtPainter old) => old.kind != kind;
}

/// A small shirt for every place in a match.
class ShirtRow extends StatelessWidget {
  const ShirtRow({super.key, required this.taken, required this.total, this.size = 24});
  final int taken;
  final int total;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Wrap(spacing: size / 8, runSpacing: size / 8, children: [
          for (var i = 0; i < total; i++) Shirt(i < taken ? ShirtKind.taken : ShirtKind.free, width: size),
        ]),
      );
}
