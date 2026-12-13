import 'dart:ui';
import 'package:flutter/material.dart';

class LedgRColors {
  LedgRColors._();

  static const Color lightCanvasTop = Color(0xFFE7EFFA);
  static const Color lightCanvasBottom = Color(0xFFF4F6FA);
  static const Color lightSurface = Color(0xEBFFFFFF);
  static const Color lightSurfaceSolid = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFCBD5E1);
  static const Color lightText = Color(0xFF0F172A);
  static const Color lightMuted = Color(0xFF475569);

  static const Color darkCanvasTop = Color(0xFF0B1120);
  static const Color darkCanvasBottom = Color(0xFF0F172A);
  static const Color darkSurface = Color(0xE60F172A);
  static const Color darkSurfaceElevated = Color(0xEB1E293B);
  static const Color darkBorder = Color(0xFF334155);
  static const Color darkText = Color(0xFFF8FAFC);
  static const Color darkMuted = Color(0xFF94A3B8);

  static const Color cobalt = Color(0xFF2563EB);
  static const Color cobaltBright = Color(0xFF3B82F6);
  static const Color emerald = Color(0xFF059669);
  static const Color emeraldDark = Color(0xFF34D399);
  static const Color crimson = Color(0xFFE11D48);
  static const Color crimsonDark = Color(0xFFFB7185);
  static const Color amber = Color(0xFFD97706);
  static const Color amberDark = Color(0xFFFBBF24);
}

class LedgRTheme {
  LedgRTheme._();

  static ThemeData light() => _build(isDark: false);
  static ThemeData dark() => _build(isDark: true);

  static ThemeData _build({required bool isDark}) {
    final bg = isDark ? LedgRColors.darkCanvasTop : LedgRColors.lightCanvasBottom;
    final surface = isDark ? LedgRColors.darkSurfaceElevated : LedgRColors.lightSurfaceSolid;
    final text = isDark ? LedgRColors.darkText : LedgRColors.lightText;
    final muted = isDark ? LedgRColors.darkMuted : LedgRColors.lightMuted;
    final border = isDark ? LedgRColors.darkBorder : LedgRColors.lightBorder;
    final primary = isDark ? LedgRColors.cobaltBright : LedgRColors.cobalt;

    return ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      scaffoldBackgroundColor: bg,
      colorScheme: ColorScheme(
        brightness: isDark ? Brightness.dark : Brightness.light,
        primary: primary,
        onPrimary: Colors.white,
        primaryContainer: isDark ? const Color(0xFF1E3A8A) : const Color(0xFFDBEAFE),
        onPrimaryContainer: isDark ? const Color(0xFFDBEAFE) : const Color(0xFF1E3A8A),
        secondary: primary,
        onSecondary: Colors.white,
        secondaryContainer: isDark ? const Color(0x331E293B) : const Color(0x52FFFFFF),
        onSecondaryContainer: text,
        surfaceContainerHighest: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
        error: isDark ? LedgRColors.crimsonDark : LedgRColors.crimson,
        onError: Colors.white,
        surface: surface,
        onSurface: text,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          side: BorderSide(color: border.withValues(alpha: isDark ? 0.7 : 0.85)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: primary),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return primary;
            }
            return isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.white.withValues(alpha: 0.36);
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return Colors.white;
            }
            return text;
          }),
          iconColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return Colors.white;
            }
            return muted;
          }),
          side: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return BorderSide(color: primary, width: 1.2);
            }
            return BorderSide(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.2)
                  : border.withValues(alpha: 0.75),
            );
          }),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: isDark ? LedgRColors.darkSurface : LedgRColors.lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: border.withValues(alpha: 0.7)),
        ),
      ),
      dividerColor: border.withValues(alpha: 0.6),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF172033) : const Color(0xFFF8FAFC),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border.withValues(alpha: 0.85)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: LedgRColors.cobalt, width: 1.6),
        ),
        labelStyle: TextStyle(color: muted, fontSize: 13),
        hintStyle: TextStyle(color: muted.withValues(alpha: 0.7), fontSize: 13),
      ),
      textTheme: TextTheme(
        headlineMedium: TextStyle(color: text, fontWeight: FontWeight.w800, letterSpacing: -0.4),
        titleLarge: TextStyle(color: text, fontWeight: FontWeight.w700, letterSpacing: -0.2),
        titleMedium: TextStyle(color: text, fontWeight: FontWeight.w600),
        bodyMedium: TextStyle(color: text),
        bodySmall: TextStyle(color: muted),
      ),
    );
  }

  static TextStyle monoStyle(
    BuildContext context, {
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return TextStyle(
      fontFamily: 'monospace',
      fontFeatures: const [FontFeature.tabularFigures()],
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ?? (isDark ? LedgRColors.darkText : LedgRColors.lightText),
    );
  }
}

class LedgRBackdrop extends StatelessWidget {
  final Widget child;

  const LedgRBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [LedgRColors.darkCanvasTop, LedgRColors.darkCanvasBottom]
              : const [LedgRColors.lightCanvasTop, LedgRColors.lightCanvasBottom],
        ),
      ),
      child: child,
    );
  }
}

class LedgRGlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final Color? borderColor;
  final bool crystal;
  final double? blurSigma;

  const LedgRGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin,
    this.onTap,
    this.borderColor,
    this.crystal = false,
    this.blurSigma,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = crystal
        ? (isDark
            ? const Color(0xFF0F172A).withValues(alpha: 0.24)
            : Colors.white.withValues(alpha: 0.24))
        : (isDark ? LedgRColors.darkSurface : LedgRColors.lightSurface);
    final border = borderColor ??
        (crystal
            ? (isDark
                ? Colors.white.withValues(alpha: 0.18)
                : Colors.white.withValues(alpha: 0.65))
            : (isDark
                ? LedgRColors.darkBorder.withValues(alpha: 0.75)
                : LedgRColors.lightBorder.withValues(alpha: 0.8)));

    final content = Material(
      type: MaterialType.transparency,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: onTap != null
          ? InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Padding(padding: padding, child: child),
            )
          : Padding(padding: padding, child: child),
    );

    final decoration = BoxDecoration(
      color: cardColor,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: border),
      boxShadow: [
        BoxShadow(
          color: (isDark ? Colors.black : const Color(0xFF0F172A))
              .withValues(alpha: crystal ? (isDark ? 0.22 : 0.08) : (isDark ? 0.28 : 0.05)),
          blurRadius: crystal ? 22 : 16,
          offset: const Offset(0, 8),
        ),
      ],
    );

    if (crystal) {
      return Container(
        margin: margin,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: decoration.boxShadow,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: blurSigma ?? 14,
              sigmaY: blurSigma ?? 14,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: border),
              ),
              child: content,
            ),
          ),
        ),
      );
    }

    return Container(
      margin: margin,
      decoration: decoration,
      child: content,
    );
  }
}
