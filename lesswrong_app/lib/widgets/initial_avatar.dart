import 'package:material_ui/material_ui.dart';

/// The site has no profile pictures, so people get their initial, in a colour
/// that stays the same for them.
class InitialAvatar extends StatelessWidget {
  const InitialAvatar(this.name, {this.radius = 20, super.key});

  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    // `hashCode` differs between runs; this does not.
    final hue = name.codeUnits.fold(0, (sum, unit) => (sum * 31 + unit) % 360);
    final isDark = brightness == Brightness.dark;
    final background = HSLColor.fromAHSL(
      1,
      hue.toDouble(),
      0.25,
      isDark ? 0.28 : 0.86,
    ).toColor();
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: radius,
        backgroundColor: background,
        foregroundColor: isDark ? Colors.white : Colors.black87,
        child: Text(
          name.isEmpty ? '?' : name.characters.first.toUpperCase(),
          style: TextStyle(fontSize: radius * 0.85),
        ),
      ),
    );
  }
}
