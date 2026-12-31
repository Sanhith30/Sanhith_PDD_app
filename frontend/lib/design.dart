import 'dart:ui' show ImageFilter;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show HapticFeedback, SystemUiOverlayStyle;
import 'equalizer.dart';

export 'equalizer.dart';
part 'palette.dart';
part 'motion.dart';
part 'surfaces.dart';

abstract final class Sentry {
  static const brand = Color(0xFF7B1E3A);
  static const wine = Color(0xFF641832);
  static const gold = Color(0xFFC9A84C);
  static const champagne = Color(0xFFF9D99F);
  static const paper = Color(0xFFF8F7F5);
  static const ink = Color(0xFF242128);
  static const secondary = Color(0xFF695F65);
  static const line = Color(0xFFE6DFE1);
  static const rose = Color(0xFFF5E9ED);
  static const field = Color(0xFFF7F5F5);
  static const high = Color(0xFFAE222C);
  static const intermediate = Color(0xFF884A0B);
  static const low = Color(0xFF087D61);
  static const radius = BorderRadius.all(Radius.circular(14));
  static const panelRadius = BorderRadius.all(Radius.circular(22));
  static const lift = [
    BoxShadow(
      color: Color(0x11502D38),
      blurRadius: 24,
      spreadRadius: -6,
      offset: Offset(0, 9),
    ),
    BoxShadow(
      color: Color(0x08442D36),
      blurRadius: 5,
      spreadRadius: -1,
      offset: Offset(0, 2),
    ),
  ];
  static const panel = BoxDecoration(
    color: Colors.white,
    border: Border.fromBorderSide(BorderSide(color: Color(0xFFEDE6E5))),
    borderRadius: panelRadius,
    boxShadow: lift,
  );
  static const dock = BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    boxShadow: [
      BoxShadow(
        color: Color(0x1053172B),
        blurRadius: 22,
        offset: Offset(0, -4),
      ),
    ],
  );
  static const cover = BoxDecoration(
    color: wine,
    image: DecorationImage(
      image: AssetImage('assets/images/satin.webp'),
      fit: BoxFit.cover,
      alignment: Alignment(0, .32),
      colorFilter: ColorFilter.mode(Color(0x44300315), BlendMode.srcOver),
    ),
  );
  static const header = TextStyle(
    color: ink,
    fontSize: 26,
    fontWeight: FontWeight.w700,
    height: 1.16,
    letterSpacing: -.8,
  );
  static const section = TextStyle(
    color: ink,
    fontSize: 17,
    fontWeight: FontWeight.w700,
    height: 1.24,
    letterSpacing: -.38,
  );
  static const outline = OutlineInputBorder(
    borderRadius: radius,
    borderSide: BorderSide(color: line),
  );

  static final theme = _theme(const SentryPalette.light());
  static final darkTheme = _theme(const SentryPalette.dark());

  static ThemeData _theme(SentryPalette p) {
    final dark = p.isDark;
    final ink = p.ink;
    final secondary = p.secondary;
    final line = p.line;
    final brand = p.brand;
    final wine = p.wine;
    final paper = p.paper;
    final rose = p.rose;
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Roboto',
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          ...const PageTransitionsTheme().builders,
          for (final platform in TargetPlatform.values)
            if (kIsWeb || platform == TargetPlatform.android)
              platform: const SentryPageTransitions(),
        },
      ),
      extensions: [p],
      colorScheme: ColorScheme.fromSeed(
        seedColor: Sentry.brand,
        brightness: dark ? Brightness.dark : Brightness.light,
        primary: brand,
        onPrimary: dark ? const Color(0xFF410F24) : Colors.white,
        secondary: wine,
        onSecondary: dark ? const Color(0xFF410F24) : null,
        secondaryContainer: rose,
        onSecondaryContainer: wine,
        surface: p.surface,
        surfaceContainerLowest: dark ? paper : null,
        surfaceContainerLow: dark ? p.surface : null,
        surfaceContainer: dark ? p.raised : null,
        surfaceContainerHigh: dark ? const Color(0xFF312D35) : null,
        surfaceContainerHighest: dark ? const Color(0xFF403A43) : null,
        onSurface: ink,
        onSurfaceVariant: secondary,
        outline: dark ? const Color(0xFF938592) : null,
        outlineVariant: line,
        error: p.high,
      ),
      scaffoldBackgroundColor: paper,
      canvasColor: dark ? p.surface : null,
      textTheme: const TextTheme(
        headlineSmall: TextStyle(
          fontWeight: FontWeight.w700,
          letterSpacing: -.65,
        ),
        titleLarge: TextStyle(fontWeight: FontWeight.w700, letterSpacing: -.52),
        titleMedium: TextStyle(
          fontWeight: FontWeight.w600,
          letterSpacing: -.15,
        ),
        bodyLarge: TextStyle(letterSpacing: .05),
        bodyMedium: TextStyle(letterSpacing: .08),
        labelLarge: TextStyle(fontWeight: FontWeight.w600, letterSpacing: .05),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.raised,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shadowColor: dark ? Colors.black54 : const Color(0x404B1D2D),
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: line),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: dark ? p.ink : Sentry.ink,
          borderRadius: const BorderRadius.all(Radius.circular(9)),
        ),
        textStyle: TextStyle(
          color: dark ? p.paper : Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        waitDuration: const Duration(milliseconds: 420),
      ),
      switchTheme: dark
          ? SwitchThemeData(
              thumbColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.disabled)) return null;
                return states.contains(WidgetState.selected)
                    ? brand
                    : secondary;
              }),
              trackColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.disabled)) return null;
                return states.contains(WidgetState.selected)
                    ? p.actionDeep
                    : p.field;
              }),
            )
          : null,
      textSelectionTheme: dark
          ? TextSelectionThemeData(
              cursorColor: brand,
              selectionColor: brand.withValues(alpha: .26),
              selectionHandleColor: brand,
            )
          : null,
      focusColor: brand.withValues(alpha: .18),
      hoverColor: brand.withValues(alpha: .055),
      splashColor: brand.withValues(alpha: .07),
      dividerColor: line,
      dividerTheme: DividerThemeData(color: line, thickness: 1),
      appBarTheme: AppBarThemeData(
        backgroundColor: paper,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        shadowColor: dark ? Colors.black38 : const Color(0x184B1D2D),
        scrolledUnderElevation: 1,
        elevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: 'Roboto',
          color: ink,
          fontWeight: FontWeight.w700,
          fontSize: 19,
          letterSpacing: -.35,
        ),
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: panelRadius,
          side: BorderSide(color: line),
        ),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: panelRadius,
          side: BorderSide(color: line),
        ),
        elevation: 10,
        shadowColor: dark ? Colors.black54 : const Color(0x484B1D2D),
        backgroundColor: p.raised,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -.36,
          color: ink,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.raised,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        fillColor: dark ? p.field : null,
        hintStyle: TextStyle(color: secondary, fontSize: 14),
        floatingLabelStyle: TextStyle(
          color: brand,
          fontWeight: FontWeight.w600,
        ),
        prefixIconColor: secondary,
        suffixIconColor: secondary,
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(width: 1.5, color: brand),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: const RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.action,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          shape: const RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          shadowColor: Colors.transparent,
          shape: const RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        indicatorColor: rose,
        indicatorShape: const RoundedRectangleBorder(
          borderRadius: Sentry.radius,
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? wine : secondary,
            size: 22,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            color: active ? wine : secondary,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          );
        }),
        height: 70,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: dark ? p.raised : ink,
        contentTextStyle: dark ? TextStyle(color: ink, fontSize: 14) : null,
        actionTextColor: dark ? champagne : null,
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(borderRadius: radius),
      ),
    );
  }
}

/// Preserve the children and their state when the available width changes.
class ClinicalColumns extends StatelessWidget {
  const ClinicalColumns({
    super.key,
    required this.children,
    this.minWidth = 900,
    this.gap = 20,
    this.alignment = CrossAxisAlignment.start,
  });
  final List<Widget> children;
  final double minWidth;
  final double gap;
  final CrossAxisAlignment alignment;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      final wide =
          size.maxWidth >= minWidth * MediaQuery.textScalerOf(context).scale(1);
      return Flex(
        direction: wide ? Axis.horizontal : Axis.vertical,
        crossAxisAlignment: wide ? alignment : CrossAxisAlignment.stretch,
        children: [
          for (final child in children)
            if (child is Expanded)
              Flexible(
                flex: wide ? child.flex : 0,
                fit: FlexFit.tight,
                child: child.child,
              )
            else if (child is SizedBox && !wide)
              SizedBox(height: gap)
            else
              child,
        ],
      );
    },
  );
}
