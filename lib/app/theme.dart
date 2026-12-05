import 'package:flutter/material.dart';

// Palette alignée sur le site officiel : papier chaud, encre verte, or sobre.
const _paper = Color(0xFFFCFAF6);
const _ink = Color(0xFF17201B);
const _mute = Color(0xFF646C66);
const _line = Color(0xFFE5DFD3);
const _soft = Color(0xFFF3EFE7);
const _green = Color(0xFF1A5640);
const _green2 = Color(0xFFE3EDE7);
const _gold = Color(0xFF9A6F22);

const _dBg = Color(0xFF0E0B07);
const _dCard = Color(0xFF17130C);
const _dInk = Color(0xFFF1EBDD);
const _dMute = Color(0xFFBDB4A2);
const _dLine = Color(0xFF2E281C);
const _dGold = Color(0xFFE0B85C);
const _dGreen = Color(0xFF8FC3A3);

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final base = ColorScheme.fromSeed(seedColor: _green, brightness: b);
  final scheme = base.copyWith(
    primary: dark ? _dGold : _green,
    onPrimary: dark ? _dBg : Colors.white,
    primaryContainer: dark ? const Color(0xFF3A2E14) : _green2,
    onPrimaryContainer: dark ? _dInk : _ink,
    secondary: dark ? _dGreen : _gold,
    onSecondary: dark ? const Color(0xFF2A1F08) : Colors.white,
    tertiary: dark ? _dGold : _gold,
    surface: dark ? _dBg : _paper,
    onSurface: dark ? _dInk : _ink,
    onSurfaceVariant: dark ? _dMute : _mute,
    surfaceContainerLowest: dark ? _dCard : Colors.white,
    surfaceContainerLow: dark ? const Color(0xFF14110A) : _soft,
    surfaceContainer: dark ? const Color(0xFF1D1810) : const Color(0xFFEDE7DA),
    surfaceContainerHigh: dark ? const Color(0xFF241E13) : const Color(0xFFE7E0D1),
    outline: dark ? _dLine : _line,
    outlineVariant: dark ? _dLine : _line,
  );
  final ink = dark ? _dInk : _ink;
  final line = dark ? _dLine : _line;
  final text = ThemeData(brightness: b).textTheme.apply(bodyColor: ink, displayColor: ink);
  const radius = 14.0;
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    cardColor: scheme.surfaceContainerLowest,
    splashFactory: InkRipple.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      elevation: 0,
      shape: Border(bottom: BorderSide(color: line)),
      titleTextStyle: TextStyle(fontFamily: 'serif', fontSize: 20, fontWeight: FontWeight.w700, color: ink),
      iconTheme: IconThemeData(color: ink),
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLowest,
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius), side: BorderSide(color: line)),
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.horizontal(right: Radius.circular(16))),
      width: 312,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: scheme.primary,
      selectedColor: scheme.primary,
      selectedTileColor: scheme.primaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      minLeadingWidth: 28,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      showDragHandle: true,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: line)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLowest,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: scheme.primary, width: 1.5)),
    ),
    dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
    textTheme: text.copyWith(
      headlineLarge: text.headlineLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.5, fontFamily: 'serif'),
      headlineMedium: text.headlineMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.4, fontFamily: 'serif', height: 1.15),
      headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700, height: 1.2, fontFamily: 'serif'),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -.15, fontFamily: 'serif'),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      bodyLarge: text.bodyLarge?.copyWith(height: 1.7, fontFamily: 'serif'),
      bodyMedium: text.bodyMedium?.copyWith(height: 1.55),
      labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      elevation: 0,
      backgroundColor: scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.primaryContainer,
      indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
            fontSize: 11.5,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: states.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant,
          )),
      iconTheme: WidgetStateProperty.resolveWith((states) =>
          IconThemeData(color: states.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant)),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: dark ? const Color(0xFF0A0805) : scheme.surfaceContainerLowest,
      indicatorColor: scheme.primaryContainer,
      selectedIconTheme: IconThemeData(color: scheme.primary),
      unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        elevation: 0,
        textStyle: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: .3),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        side: BorderSide(color: line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      side: BorderSide(color: line),
      labelStyle: TextStyle(fontWeight: FontWeight.w600, color: ink),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: scheme.primaryContainer,
    ),
  );
}
