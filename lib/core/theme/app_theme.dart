import 'package:material_ui/material_ui.dart';

class AppTheme {
  static const primary = Color(0xFF14532D);
  static const secondary = Color(0xFF16A34A);
  static const accent = Color(0xFFDCFCE7);
  static const background = Color(0xFFF5F8F3);
  static const textColor = Color(0xFF17251B);

  static ThemeData get light {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        brightness: Brightness.light,
      ).copyWith(primary: primary, onPrimary: Colors.white),
      scaffoldBackgroundColor: background,
    );
  }

  static ThemeData get dark {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: secondary,
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: const Color(0xFF101A13),
    );
  }
}
