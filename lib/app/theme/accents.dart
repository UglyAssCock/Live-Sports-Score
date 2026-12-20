import 'package:material_ui/material_ui.dart';

/// Accent palette. Each accent has a bright variant for dark surfaces and a
/// deeper variant that keeps contrast on light surfaces.
enum Accent {
  lavender(Color(0xFFC4A1FF), Color(0xFF8B5CF6), 'Lavender'),
  volt(Color(0xFFB8F23A), Color(0xFF4D7C0F), 'Volt'),
  electric(Color(0xFF4C9BFF), Color(0xFF1D5FD1), 'Electric'),
  ember(Color(0xFFFF8A3D), Color(0xFFC2510C), 'Ember'),
  ruby(Color(0xFFFF5470), Color(0xFFC81E45), 'Ruby'),
  violet(Color(0xFFA78BFA), Color(0xFF6D3FE0), 'Violet'),
  teal(Color(0xFF2DD4BF), Color(0xFF0F8A7C), 'Teal'),
  // Unlocked for 24 hours by an optional rewarded ad.
  gold(Color(0xFFF5C542), Color(0xFF9A6B00), 'Gold', premium: true),
  aurora(Color(0xFF5EEAD4), Color(0xFF0E7490), 'Aurora', premium: true),
  rose(Color(0xFFF9A8D4), Color(0xFFBE185D), 'Rosé', premium: true);

  const Accent(this.onDark, this.onLight, this.label, {this.premium = false});

  final Color onDark;
  final Color onLight;
  final String label;
  final bool premium;

  Color forBrightness(Brightness b) => b == Brightness.dark ? onDark : onLight;

  /// Soft two-stop gradient used for selected pills and primary buttons.
  List<Color> gradient(Brightness b) {
    final hsl = HSLColor.fromColor(forBrightness(b));
    final light = hsl.withLightness((hsl.lightness + 0.22).clamp(0, 0.9)).toColor();
    return [light, forBrightness(b)];
  }
}
