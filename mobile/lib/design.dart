import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Semantic color tokens from DESIGN.md. Read them through `context.colors`.
class ScribeColors {
  const ScribeColors._({
    required this.canvas,
    required this.surface,
    required this.primaryText,
    required this.secondaryText,
    required this.tertiaryText,
    required this.accent,
    required this.accentText,
    required this.accentSoft,
    required this.separator,
    required this.strongSeparator,
    required this.success,
    required this.danger,
    required this.dangerFill,
    required this.warningSurface,
    required this.infoSurface,
  });

  static const light = ScribeColors._(
    canvas: Color(0xFFF2F2F7),
    surface: Color(0xFFFFFFFF),
    primaryText: Color(0xFF1C1C1E),
    secondaryText: Color(0xFF63636B),
    tertiaryText: Color(0xFF74747C),
    accent: Color(0xFF0066D6),
    accentText: Color(0xFF005BC4),
    accentSoft: Color(0xFFE8F1FF),
    separator: Color(0xFFE5E5EA),
    strongSeparator: Color(0xFFC7C7CC),
    success: Color(0xFF248A3D),
    danger: Color(0xFFC9342D),
    dangerFill: Color(0xFFC9342D),
    warningSurface: Color(0xFFFFEBE9),
    infoSurface: Color(0xFFE8F1FF),
  );

  static const dark = ScribeColors._(
    canvas: Color(0xFF000000),
    surface: Color(0xFF1C1C1E),
    primaryText: Color(0xFFF2F2F7),
    secondaryText: Color(0xFFAEAEB2),
    tertiaryText: Color(0xFF98989F),
    accent: Color(0xFF1473E6),
    accentText: Color(0xFF7DB7FF),
    accentSoft: Color(0xFF12294A),
    separator: Color(0xFF38383A),
    strongSeparator: Color(0xFF636366),
    success: Color(0xFF30D158),
    danger: Color(0xFFFF7A73),
    dangerFill: Color(0xFFC9342D),
    warningSurface: Color(0xFF3D1A18),
    infoSurface: Color(0xFF12294A),
  );

  final Color canvas;
  final Color surface;
  final Color primaryText;
  final Color secondaryText;
  final Color tertiaryText;
  final Color accent;
  final Color accentText;
  final Color accentSoft;
  final Color separator;
  final Color strongSeparator;
  final Color success;
  final Color danger;
  final Color dangerFill;
  final Color warningSurface;
  final Color infoSurface;
}

/// Layout constants from DESIGN.md.
class ScribeSpacing {
  static const double screenMargin = 20;
  static const double panelPadding = 16;
  static const double majorSectionGap = 26;
  static const double relatedGap = 10;
  static const double panelRadius = 20;
  static const double controlRadius = 12;
  static const double minTarget = 44;
}

/// Type scale from DESIGN.md. Platform sans-serif; never clamp text scale.
class ScribeType {
  const ScribeType(this._colors);

  final ScribeColors _colors;

  TextStyle get hero => TextStyle(
    fontSize: 34,
    fontWeight: FontWeight.bold,
    color: _colors.primaryText,
  );
  TextStyle get section => TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w600,
    color: _colors.primaryText,
  );
  TextStyle get wordmark => TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.bold,
    color: _colors.primaryText,
  );
  TextStyle get title => TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w600,
    color: _colors.primaryText,
  );
  TextStyle get body => TextStyle(fontSize: 16, color: _colors.primaryText);
  TextStyle get metadata =>
      TextStyle(fontSize: 13, color: _colors.secondaryText);
  TextStyle get sectionLabel =>
      TextStyle(fontSize: 12, color: _colors.tertiaryText, height: 1.1);
}

extension ScribeContext on BuildContext {
  ScribeColors get colors => Theme.of(this).brightness == Brightness.dark
      ? ScribeColors.dark
      : ScribeColors.light;

  ScribeType get type => ScribeType(colors);
}

ThemeData scribeTheme([Brightness brightness = Brightness.light]) {
  final isDark = brightness == Brightness.dark;
  final colors = isDark ? ScribeColors.dark : ScribeColors.light;
  final base = ThemeData(brightness: brightness, useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: colors.canvas,
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: isDark ? colors.accentText : colors.accent,
      onPrimary: isDark ? colors.canvas : Colors.white,
      secondary: isDark ? colors.accentText : colors.accent,
      onSecondary: isDark ? colors.canvas : Colors.white,
      secondaryContainer: colors.accentSoft,
      onSecondaryContainer: colors.primaryText,
      surface: colors.surface,
      onSurface: colors.primaryText,
      onSurfaceVariant: colors.secondaryText,
      outline: colors.strongSeparator,
      outlineVariant: colors.separator,
      error: colors.danger,
      onError: isDark ? colors.canvas : Colors.white,
    ),
    textTheme: base.textTheme.apply(
      bodyColor: colors.primaryText,
      displayColor: colors.primaryText,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: colors.canvas,
      foregroundColor: colors.primaryText,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(ScribeSpacing.controlRadius),
        borderSide: BorderSide(color: colors.strongSeparator),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(ScribeSpacing.controlRadius),
        borderSide: BorderSide(color: colors.strongSeparator),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(ScribeSpacing.controlRadius),
        borderSide: BorderSide(color: colors.accent, width: 2),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: colors.primaryText,
      contentTextStyle: TextStyle(color: colors.surface),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ScribeSpacing.panelRadius),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: isDark ? colors.surface : colors.canvas,
    ),
  );
}

/// Opaque rounded surface, clipped to its bounds.
class SurfacePanel extends StatelessWidget {
  const SurfacePanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(ScribeSpacing.panelPadding),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(ScribeSpacing.panelRadius),
      ),
      clipBehavior: Clip.antiAlias,
      padding: padding,
      child: child,
    );
  }
}

/// Filled primary action or tinted secondary action. 44pt minimum target.
class ScribeAction extends StatelessWidget {
  const ScribeAction({
    super.key,
    required this.label,
    this.onPressed,
    this.secondary = false,
    this.danger = false,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool secondary;
  final bool danger;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final Color fill = danger
        ? context.colors.dangerFill
        : secondary
        ? context.colors.accentSoft
        : context.colors.accent;
    final Color foreground = danger
        ? Colors.white
        : secondary
        ? context.colors.accentText
        : Colors.white;

    return SizedBox(
      height: ScribeSpacing.minTarget,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: fill,
          foregroundColor: foreground,
          disabledBackgroundColor: fill.withValues(alpha: 0.4),
          disabledForegroundColor: foreground.withValues(alpha: 0.6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ScribeSpacing.controlRadius),
          ),
        ),
        onPressed: onPressed == null || busy ? null : onPressed,
        child: busy
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: foreground,
                ),
              )
            : Text(
                label,
                style: context.type.title.copyWith(color: foreground),
              ),
      ),
    );
  }
}

/// Selectable capsule with selected semantics and a 44pt target.
class FilterPill extends StatelessWidget {
  const FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ScribeSpacing.minTarget / 2),
        child: Container(
          height: ScribeSpacing.minTarget - 4,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? context.colors.accent : context.colors.surface,
            borderRadius: BorderRadius.circular(ScribeSpacing.minTarget / 2),
            border: Border.all(
              color: selected
                  ? context.colors.accent
                  : context.colors.strongSeparator,
            ),
          ),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : context.colors.primaryText,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sentence-case metadata on a quiet neutral fill, with wrapping.
class NoteFact extends StatelessWidget {
  const NoteFact({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: context.colors.canvas,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text, style: context.type.metadata),
    );
  }
}

/// An icon and explanation for information or errors.
class InlineNotice extends StatelessWidget {
  const InlineNotice({
    super.key,
    required this.message,
    this.isError = false,
    this.onRetry,
  });

  final String message;
  final bool isError;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(ScribeSpacing.panelPadding),
      decoration: BoxDecoration(
        color: isError
            ? context.colors.warningSurface
            : context.colors.infoSurface,
        borderRadius: BorderRadius.circular(ScribeSpacing.controlRadius),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError
                ? CupertinoIcons.exclamationmark_triangle
                : CupertinoIcons.info,
            size: 20,
            color: isError ? context.colors.danger : context.colors.accentText,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: context.type.body)),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

/// A familiar glyph in a tinted 40-point tile.
class CategoryMark extends StatelessWidget {
  const CategoryMark({super.key, required this.icon, this.tint, this.soft});

  final IconData icon;
  final Color? tint;
  final Color? soft;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: soft ?? context.colors.accentSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 20, color: tint ?? context.colors.accent),
    );
  }
}

/// Readable sentence-case status with a dot.
class StatusTag extends StatelessWidget {
  const StatusTag({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: context.type.metadata),
      ],
    );
  }
}

/// Restrained section hierarchy text.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: context.type.sectionLabel.copyWith(letterSpacing: 0.5),
    );
  }
}

/// App wordmark.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key});

  @override
  Widget build(BuildContext context) {
    return Text('RackPeek', style: context.type.wordmark);
  }
}

/// Cupertino activity indicator.
class ScribeSpinner extends StatelessWidget {
  const ScribeSpinner({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(ScribeSpacing.majorSectionGap),
        child: CupertinoActivityIndicator(radius: 14),
      ),
    );
  }
}

/// Scrollable, safe-area-aware column with screen margins.
class ScribeSheet extends StatelessWidget {
  const ScribeSheet({
    super.key,
    required this.children,
    this.scrollable = true,
    this.horizontalPadding = ScribeSpacing.screenMargin,
    this.sectionGap = ScribeSpacing.majorSectionGap,
  });

  final List<Widget> children;
  final bool scrollable;
  final double horizontalPadding;
  final double sectionGap;

  @override
  Widget build(BuildContext context) {
    final Column content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _spaced(children, sectionGap),
    );

    if (!scrollable) {
      return SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          child: content,
        ),
      );
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: horizontalPadding,
          vertical: 8,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _spaced(children, sectionGap),
        ),
      ),
    );
  }

  static List<Widget> _spaced(List<Widget> children, double sectionGap) {
    final List<Widget> result = [];
    for (var i = 0; i < children.length; i++) {
      result.add(children[i]);
      if (i < children.length - 1) {
        result.add(SizedBox(height: sectionGap));
      }
    }
    return result;
  }
}
