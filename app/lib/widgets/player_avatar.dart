import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// A circle with the player's initials.
class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar(this.name, {super.key, this.radius = 20});
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final initials = [
      if (words.isNotEmpty) words.first.characters.first,
      if (words.length > 1) words.last.characters.first,
    ].join();
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: radius,
        backgroundColor: const Color(0xFFDDEBE1),
        foregroundColor: AppColors.pitch,
        child: Text(initials, style: TextStyle(fontWeight: FontWeight.w700, fontSize: radius * 0.7)),
      ),
    );
  }
}
