import 'package:material_ui/material_ui.dart';

import 'domain.dart' show priorities;

const blue = Color(0xff2854d8);
const priorityColors = [
  Color(0xffb62d45),
  Color(0xff945000),
  Color(0xff0b7066),
  Color(0xff536680),
];
const _nightPriority = [
  Color(0xffff9cab),
  Color(0xffffc588),
  Color(0xff7bdbca),
  Color(0xffb8c8e1),
];
Color priorityInk(BuildContext context, int index) =>
    (Theme.of(context).brightness == Brightness.dark
    ? _nightPriority
    : priorityColors)[index];

ThemeData makeTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final bg = dark ? const Color(0xff101623) : const Color(0xfff3f6fb);
  final ink = dark ? const Color(0xfff1f5ff) : const Color(0xff16243c);
  final secondary = dark ? const Color(0xffb1bfd6) : const Color(0xff53647d);
  final paper = dark ? const Color(0xff1b2435) : Colors.white;
  final subtle = dark ? const Color(0xff252f44) : const Color(0xffedf2fa);
  final rule = dark ? const Color(0xff344158) : const Color(0xffdde5f1);
  final accent = dark ? const Color(0xffa9c3ff) : blue;
  final tint = dark ? const Color(0xff253d6c) : const Color(0xffe4edff);
  final scheme = ColorScheme.fromSeed(seedColor: blue, brightness: brightness)
      .copyWith(
        primary: accent,
        onPrimary: dark ? const Color(0xff082460) : Colors.white,
        primaryContainer: tint,
        onPrimaryContainer: dark
            ? const Color(0xffdbe6ff)
            : const Color(0xff1d46b3),
        secondary: accent,
        secondaryContainer: tint,
        onSecondaryContainer: accent,
        surface: paper,
        onSurface: ink,
        surfaceContainer: subtle,
        surfaceContainerLow: bg,
        surfaceContainerHigh: subtle,
        surfaceContainerHighest: rule,
        onSurfaceVariant: secondary,
        outlineVariant: rule,
        error: dark ? _nightPriority.first : priorityColors.first,
      );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  final type = base.textTheme.apply(bodyColor: ink, displayColor: ink);
  OutlineInputBorder field(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide(color: color, width: width),
      );
  RoundedRectangleBorder rounded(double radius) =>
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
  final text = type.copyWith(
    titleLarge: type.titleLarge!.copyWith(
      fontSize: 21,
      height: 1.32,
      fontWeight: FontWeight.w700,
      color: ink,
    ),
    titleMedium: type.titleMedium!.copyWith(
      fontSize: 17,
      height: 1.35,
      fontWeight: FontWeight.w600,
      color: ink,
    ),
    bodyLarge: type.bodyLarge!.copyWith(fontSize: 16, height: 1.45, color: ink),
    bodyMedium: type.bodyMedium!.copyWith(
      fontSize: 14,
      height: 1.48,
      color: ink,
    ),
    bodySmall: type.bodySmall!.copyWith(
      fontSize: 13,
      height: 1.48,
      color: secondary,
    ),
    labelLarge: type.labelLarge!.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.36,
    ),
  );
  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: bg,
    dividerColor: rule,
    appBarTheme: AppBarThemeData(
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: bg,
      foregroundColor: ink,
      titleTextStyle: text.titleLarge,
      centerTitle: false,
      surfaceTintColor: Colors.transparent,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: secondary,
      textColor: ink,
      horizontalTitleGap: 12,
      minLeadingWidth: 22,
      titleTextStyle: text.bodyLarge?.copyWith(
        fontWeight: FontWeight.w500,
        fontSize: 15,
      ),
      subtitleTextStyle: text.bodySmall,
      minVerticalPadding: 10,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: bg,
      helperMaxLines: 4,
      errorMaxLines: 4,
      hintStyle: text.bodyLarge!.copyWith(
        color: secondary,
        fontSize: 15,
        fontWeight: FontWeight.w400,
      ),
      labelStyle: text.bodyLarge!.copyWith(color: secondary),
      floatingLabelStyle: text.bodyLarge!.copyWith(
        color: accent,
        fontWeight: FontWeight.w600,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: field(rule),
      enabledBorder: field(rule),
      focusedBorder: field(accent, 1.6),
      errorBorder: field(scheme.error),
      focusedErrorBorder: field(scheme.error, 1.6),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 66,
      backgroundColor: paper,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      indicatorColor: tint,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 23,
          color: states.contains(WidgetState.selected) ? accent : secondary,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelMedium!.copyWith(
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected) ? accent : secondary,
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: paper,
      selectedColor: tint,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      showCheckmark: false,
      labelStyle: WidgetStateTextStyle.resolveWith(
        (states) => text.labelLarge!.copyWith(
          fontWeight: FontWeight.w600,
          fontSize: 13,
          color: states.contains(WidgetState.selected) ? accent : secondary,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 46),
        shape: rounded(14),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 46),
        shape: rounded(14),
        side: BorderSide(color: rule),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      ),
    ),
    cardTheme: CardThemeData(
      color: paper,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: rounded(18),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: paper,
      elevation: 5,
      shadowColor: Colors.black26,
      shape: rounded(16),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: paper,
      shape: rounded(24),
      titleTextStyle: text.titleLarge,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: paper,
      modalBackgroundColor: paper,
      dragHandleColor: scheme.outlineVariant,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      constraints: const BoxConstraints(maxWidth: 680),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      elevation: 1,
      shape: rounded(14),
      backgroundColor: dark ? const Color(0xffdfe9fc) : const Color(0xff182842),
      contentTextStyle: text.bodyMedium!.copyWith(
        color: dark ? const Color(0xff14223b) : Colors.white,
        fontSize: 14,
        height: 1.4,
      ),
      actionTextColor: dark ? const Color(0xff143eaa) : const Color(0xffbcd3ff),
    ),
    dividerTheme: DividerThemeData(color: rule, thickness: .8, space: 1),
  );
}

class PriorityPill extends StatelessWidget {
  final int priority;
  const PriorityPill(this.priority, {super.key});
  @override
  Widget build(BuildContext context) {
    final color = priorityInk(context, priority);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        child: Text(
          priorities[priority],
          style: TextStyle(
            color: color,
            fontSize: 12,
            height: 1.3,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// Shared paper surface for related controls. The ambient Material clips ink effects.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    this.divided = false,
  });
  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  final bool divided;
  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: divided
            ? [
                for (var i = 0; i < children.length; i++) ...[
                  if (i != 0) const Divider(),
                  children[i],
                ],
              ]
            : children,
      ),
    ),
  );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.trailing, this.top = 22});
  final String title;
  final Widget? trailing;
  final double top;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(2, top, 2, 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        if (trailing != null)
          Flexible(
            fit: FlexFit.loose,
            child: Align(
              widthFactor: 1,
              alignment: Alignment.centerRight,
              child: trailing,
            ),
          ),
      ],
    ),
  );
}

class HintLine extends StatelessWidget {
  const HintLine(this.text, {super.key, this.icon});
  final String text;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (icon != null) ...[
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            icon,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            size: 16,
          ),
        ),
        const SizedBox(width: 7),
      ],
      Expanded(child: Text(text, style: Theme.of(context).textTheme.bodySmall)),
    ],
  );
}

class PageFrame extends StatelessWidget {
  const PageFrame({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: child,
      ),
    ),
  );
}

class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.color});
  final IconData icon;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final tone = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tone.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, size: 21, color: tone),
    );
  }
}
