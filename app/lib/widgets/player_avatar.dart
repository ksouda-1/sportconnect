import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// "Can Öztürk" → "CÖ"
String initials(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  return [
    if (words.isNotEmpty) words.first.characters.first,
    if (words.length > 1) words.last.characters.first,
  ].join();
}

/// A circle with the player's initials.
class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar(this.name, {super.key, this.radius = 20});
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CircleAvatar(
          radius: radius,
          backgroundColor: AppColors.ink,
          child: Text(
            initials(name),
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: radius * 0.75, color: AppColors.night),
          ),
        ),
      );
}
