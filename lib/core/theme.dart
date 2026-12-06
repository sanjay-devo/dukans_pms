import 'package:flutter/material.dart';

/// Monochrome tokens (Core design): ink #0d0d0d, page #fcfcfc, colour only for status.
class Tok {
  static const ink = Color(0xFF0D0D0D), page = Color(0xFFFCFCFC), soft = Color(0xFFF3F3F3), secondary = Color(0xFF5D5D5D);
  static const hairline = Color(0xFFE8E8E8), info = Color(0xFF0285FF), success = Color(0xFF00A240), danger = Color(0xFFE02E2A), warning = Color(0xFFE25507);
  static const darkPage = Color(0xFF000000), darkSurface = Color(0xFF212121), darkText2 = Color(0xFFCDCDCD), darkControl = Color(0xFF414141);
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final ink = dark ? Colors.white : Tok.ink;
  final onInk = dark ? Tok.ink : Colors.white;
  final page = dark ? Tok.darkPage : Tok.page;
  final surface = dark ? Tok.darkSurface : Colors.white;
  final soft = dark ? Tok.darkControl : Tok.soft;
  final line = dark ? Colors.white24 : Tok.hairline;
  final scheme = ColorScheme(
    brightness: b, primary: ink, onPrimary: onInk, secondary: dark ? Tok.darkText2 : Tok.secondary, onSecondary: onInk,
    error: Tok.danger, onError: Colors.white, surface: page, onSurface: ink, surfaceContainerHighest: soft,
    surfaceContainer: surface, surfaceContainerLow: surface, surfaceContainerHigh: soft, outline: line, outlineVariant: line,
    secondaryContainer: soft, onSecondaryContainer: ink, primaryContainer: soft, onPrimaryContainer: ink, tertiary: Tok.info,
  );
  const pill = StadiumBorder();
  const btnText = TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, letterSpacing: -0.08);
  final field = OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: line));
  return ThemeData(
    useMaterial3: true, colorScheme: scheme, scaffoldBackgroundColor: page, brightness: b,
    textTheme: Typography.material2021(platform: TargetPlatform.android).englishLike.apply(bodyColor: ink, displayColor: ink).copyWith(
      bodyLarge: TextStyle(fontSize: 16, height: 1.5, color: ink),
      titleLarge: TextStyle(fontSize: 24, height: 28 / 24, fontWeight: FontWeight.w400, color: ink),
    ),
    appBarTheme: AppBarTheme(backgroundColor: page, foregroundColor: ink, elevation: 0, scrolledUnderElevation: 0, centerTitle: false,
        titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: ink)),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(backgroundColor: ink, foregroundColor: onInk, shape: pill, minimumSize: const Size(64, 48), textStyle: btnText)),
    elevatedButtonTheme: ElevatedButtonThemeData(style: ElevatedButton.styleFrom(backgroundColor: soft, foregroundColor: ink, elevation: 0, shape: pill, minimumSize: const Size(64, 48), textStyle: btnText)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(foregroundColor: ink, side: BorderSide(color: line), shape: pill, minimumSize: const Size(64, 48), textStyle: btnText)),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: ink, shape: pill, minimumSize: const Size(48, 48), textStyle: btnText)),
    floatingActionButtonTheme: FloatingActionButtonThemeData(backgroundColor: ink, foregroundColor: onInk, shape: pill, elevation: 1),
    inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: surface, border: field, enabledBorder: field,
        focusedBorder: field.copyWith(borderSide: BorderSide(color: ink, width: 1.5)), contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14)),
    cardTheme: CardThemeData(color: surface, elevation: 0, margin: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: line))),
    listTileTheme: ListTileThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)), iconColor: ink, minVerticalPadding: 10),
    dividerTheme: DividerThemeData(color: line, space: 1, thickness: 1),
    chipTheme: ChipThemeData(shape: const StadiumBorder(), side: BorderSide(color: line), backgroundColor: surface, selectedColor: soft),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: page, indicatorColor: soft, elevation: 0, height: 68,
        labelTextStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: ink))),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: surface, showDragHandle: true, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24)))),
    dialogTheme: DialogThemeData(backgroundColor: surface, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: ink, contentTextStyle: TextStyle(color: onInk), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
    switchTheme: SwitchThemeData(thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? onInk : null),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? ink : null)),
    checkboxTheme: CheckboxThemeData(fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? ink : null), checkColor: WidgetStatePropertyAll(onInk)),
  );
}
