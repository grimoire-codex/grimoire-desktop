import 'package:material_ui/material_ui.dart';

/// Grimoire's default dark palette: the web app's `--p-*` tokens (frontend/src/index.css).
abstract final class GrimoireColors {
  static const bgDeep = Color(0xFF0D0B0A);
  static const sidebar = Color(0xFF141110);
  static const panel = Color(0xFF1A1614);
  static const card = Color(0xFF231F1B);
  static const cardHover = Color(0xFF2D2721);
  static const input = Color(0xFF151210);
  static const border = Color(0xFF3A322A);
  static const accent = Color(0xFFC9A84C);
  static const accentBright = Color(0xFFE8C95A);
  static const onAccent = Color(0xFF1A1209);
  static const text = Color(0xFFE8E0D4);
  static const textDim = Color(0xFFB8AB9B);
  static const textMuted = Color(0xFF968879);
  static const danger = Color(0xFFE07070);
  static const success = Color(0xFF62A362);
  static const warning = Color(0xFFD98324);
  static const mark = Color(0x55C9A84C);
}

/// [phone]: controls sized for fingers, and dialogs that use the narrow screen.
ThemeData grimoireTheme({bool phone = false}) {
  const scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: GrimoireColors.accent,
    onPrimary: GrimoireColors.onAccent,
    primaryContainer: Color(0xFF3B3120),
    onPrimaryContainer: GrimoireColors.accentBright,
    secondary: Color(0xFFD4913A),
    onSecondary: GrimoireColors.onAccent,
    error: GrimoireColors.danger,
    onError: Color(0xFF1A0A08),
    errorContainer: Color(0xFF5A2620),
    onErrorContainer: Color(0xFFFDF6F4),
    surface: GrimoireColors.bgDeep,
    onSurface: GrimoireColors.text,
    onSurfaceVariant: GrimoireColors.textDim,
    surfaceContainerLowest: GrimoireColors.bgDeep,
    surfaceContainerLow: GrimoireColors.sidebar,
    surfaceContainer: GrimoireColors.panel,
    surfaceContainerHigh: GrimoireColors.card,
    surfaceContainerHighest: GrimoireColors.cardHover,
    outline: GrimoireColors.border,
    outlineVariant: Color(0xFF2A241F),
  );
  final base = ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    visualDensity: phone ? VisualDensity.standard : VisualDensity.compact,
  );
  return base.copyWith(
    scaffoldBackgroundColor: GrimoireColors.bgDeep,
    dividerTheme: const DividerThemeData(color: GrimoireColors.border, space: 1, thickness: 1),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: GrimoireColors.input,
      isDense: true,
      border: OutlineInputBorder(borderSide: BorderSide(color: GrimoireColors.border)),
      enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: GrimoireColors.border)),
    ),
    dialogTheme: phone
        ? const DialogThemeData(insetPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 20))
        : null,
    cardTheme: const CardThemeData(
      color: GrimoireColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
    ),
    tooltipTheme: const TooltipThemeData(waitDuration: Duration(milliseconds: 500)),
    textTheme: base.textTheme.apply(
      bodyColor: GrimoireColors.text,
      displayColor: GrimoireColors.text,
    ),
  );
}
