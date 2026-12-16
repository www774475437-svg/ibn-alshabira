import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

const kGreen = Color(0xFF1F5E3B);
const kGold = Color(0xFFC9A54C);
const kPaper = Color(0xFFF4ECD8);
const kInk = Color(0xFF3B2F1E);
const kTeal = Color(0xFF2E6B73);
const kTealDark = Color(0xFF1F4E55);

/// The quiet UI font of buttons, bars and titles (the reading text keeps the
/// font the reader chose in the settings).
const kUiFont = 'Tajawal';

/// Soft colours of the current palette, in the spirit of «منتقيات الشعر»:
/// a calm background, cards a shade deeper with a thin line, one accent.
class Pal {
  static bool dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  static Color bg(BuildContext c) => Theme.of(c).scaffoldBackgroundColor;
  static Color card(BuildContext c) => Theme.of(c).cardTheme.color ?? Colors.white;
  static Color line(BuildContext c) => dark(c) ? const Color(0xFF2C3238) : _lineOf(Theme.of(c).colorScheme.primary);
  static Color ink(BuildContext c) => Theme.of(c).colorScheme.onSurface;
  static Color muted(BuildContext c) => Theme.of(c).colorScheme.onSurface.withValues(alpha: .62);
  static Color accent(BuildContext c) => dark(c) ? kGold : Theme.of(c).colorScheme.primary;
  static Color soft(BuildContext c) =>
      dark(c) ? const Color(0xFF262B31) : Color.lerp(card(c), Theme.of(c).colorScheme.primary, .10)!;
  static Color _lineOf(Color p) => Color.lerp(const Color(0xFFE3E3DE), p, .10)!;
}

/// One scale of spacing for the whole app, so every page breathes alike.
abstract final class Space {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
}

/// One family of rounded corners. Things inside another keep the same
/// centre of curve (inner corner = outer corner − the gap between them).
abstract final class Corner {
  static const s = 14.0; // small chips, icon squares
  static const m = 18.0; // list rows, snack bars
  static const l = 22.0; // tiles and fields
  static const xl = 26.0; // cards
  static const sheet = 30.0; // sheets and dialogs
  static const pill = 999.0; // buttons, bars
}

/// palette: 'teal' (light, teal & gold — default), 'green' (green & gold),
/// 'black' (black & gold, always dark), 'paper' (warm paper, always light).
ThemeData buildTheme(Brightness brightness, [String fontFamily = '', String palette = 'teal']) {
  if (palette == 'black') brightness = Brightness.dark;
  if (palette == 'paper') brightness = Brightness.light;
  final dark = brightness == Brightness.dark;
  final paper = palette == 'paper';
  final calm = palette == 'tibyan';
  final teal = palette == 'teal';
  if (palette == 'shabira') return _calmTheme(dark, fontFamily, _Calm.shabira(dark));
  if (calm) return _calmTheme(dark, fontFamily, _Calm.tibyan(dark));

  final brand = paper ? const Color(0xFF6B5326) : (teal ? kTealDark : kGreen);
  final accent = dark ? kGold : (teal ? kTeal : brand);
  final surface = dark
      ? (palette == 'black' ? Colors.black : const Color(0xFF111417))
      : (paper ? const Color(0xFFF6EFDF) : (teal ? const Color(0xFFF5F8F7) : const Color(0xFFF8F6F0)));
  final cardColor = dark
      ? (palette == 'black' ? const Color(0xFF151515) : const Color(0xFF1B1F23))
      : (paper ? const Color(0xFFEFE6D1) : (teal ? const Color(0xFFECF2F1) : const Color(0xFFF0EDE4)));
  final ink = dark ? const Color(0xFFECE8E1) : (paper ? kInk : (teal ? const Color(0xFF1C3438) : const Color(0xFF1E2A22)));
  final line = dark ? const Color(0xFF2C3238) : Color.lerp(const Color(0xFFE0DED7), accent, .12)!;
  final ui = TextStyle(fontFamily: kUiFont, color: ink);

  final scheme = ColorScheme.fromSeed(
    seedColor: paper ? const Color(0xFF8A6A2F) : (teal ? kTeal : kGreen),
    brightness: brightness,
  ).copyWith(
    primary: accent,
    secondary: kGold,
    surface: surface,
    onSurface: ink,
    surfaceContainerLowest: cardColor,
    surfaceContainerLow: cardColor,
  );

  return ThemeData(
    useMaterial3: true,
    fontFamily: fontFamily.isEmpty ? null : fontFamily,
    colorScheme: scheme,
    scaffoldBackgroundColor: surface,
    extensions: [BrandColors(brand: dark ? const Color(0xFF1E2329) : brand)],
    // Bars blend with the page: no coloured band, a bold title at the start.
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      foregroundColor: ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: ui.copyWith(fontSize: 21, fontWeight: FontWeight.w700),
      toolbarTextStyle: ui,
      iconTheme: IconThemeData(color: ink),
      actionsIconTheme: IconThemeData(color: ink.withValues(alpha: .86)),
    ),
    // Soft rounded cards a shade deeper than the page, with a thin line.
    cardTheme: CardThemeData(
      elevation: 0,
      color: cardColor,
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: line)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: dark ? const Color(0xF0202328) : const Color(0xF7FFFFFF),
      surfaceTintColor: Colors.transparent,
      elevation: 10,
      shadowColor: Colors.black.withValues(alpha: .25),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: line)),
      textStyle: ui.copyWith(fontSize: 15.5, fontWeight: FontWeight.w500),
      menuPadding: const EdgeInsets.symmetric(vertical: 8),
    ),
    dialogTheme: DialogThemeData(
      surfaceTintColor: Colors.transparent,
      backgroundColor: dark ? const Color(0xFF1C1F24) : surface,
      titleTextStyle: ui.copyWith(fontSize: 20, fontWeight: FontWeight.w700),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      surfaceTintColor: Colors.transparent,
      backgroundColor: dark ? const Color(0xFF1C1F24) : surface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      iconColor: accent,
      titleTextStyle: ui.copyWith(fontSize: 16, fontWeight: FontWeight.w500),
      subtitleTextStyle: ui.copyWith(fontSize: 13.5, color: ink.withValues(alpha: .62)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: cardColor,
      selectedColor: accent.withValues(alpha: dark ? .22 : .14),
      labelStyle: ui.copyWith(fontSize: 14, fontWeight: FontWeight.w500),
      shape: StadiumBorder(side: BorderSide(color: line)),
      side: BorderSide(color: line),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: cardColor,
      hintStyle: ui.copyWith(color: ink.withValues(alpha: .5)),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: line)),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide(color: accent, width: 1.6),
      ),
    ),
    dividerTheme: DividerThemeData(color: line, space: 1),
    tabBarTheme: TabBarThemeData(
      labelStyle: ui.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
      unselectedLabelStyle: ui.copyWith(fontSize: 15, fontWeight: FontWeight.w500),
      labelColor: accent,
      unselectedLabelColor: ink.withValues(alpha: .6),
      indicatorColor: accent,
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.label,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: cardColor,
      indicatorColor: kGold.withValues(alpha: 0.25),
      elevation: 3,
    ),
    // Strong, rounded buttons with the UI font.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: const StadiumBorder(),
        minimumSize: const Size(64, 50),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        backgroundColor: dark ? kGold : accent,
        foregroundColor: dark ? Colors.black : Colors.white,
        textStyle: const TextStyle(fontFamily: kUiFont, fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        shape: const StadiumBorder(),
        minimumSize: const Size(64, 50),
        elevation: 0,
        backgroundColor: Color.lerp(cardColor, accent, .14),
        foregroundColor: accent,
        textStyle: const TextStyle(fontFamily: kUiFont, fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: const StadiumBorder(),
        minimumSize: const Size(64, 50),
        foregroundColor: accent,
        side: BorderSide(color: accent.withValues(alpha: .45), width: 1.4),
        textStyle: const TextStyle(fontFamily: kUiFont, fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accent,
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontFamily: kUiFont, fontSize: 15.5, fontWeight: FontWeight.w700),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: ink)),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: dark ? kGold : accent,
      foregroundColor: dark ? Colors.black : Colors.white,
      shape: const CircleBorder(),
      elevation: 4,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : null),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accent : null),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF2B3036) : const Color(0xFF22403F),
      contentTextStyle: const TextStyle(fontFamily: kUiFont, color: Colors.white, fontSize: 15),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    // Smooth side slide between pages, like «منتقيات الشعر» on every phone.
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
  );
}

/// «هادئ»: the look of «تبيان القرآن» — the soft grey page of the phone's settings,
/// white rounded groups with no lines, a warm brown accent and gold.
const kCalmBrown = Color(0xFF8A5E24);
const kCalmBrownDark = Color(0xFF5E3F18);
const kCalmLight = Color(0xFFD2B27A);

/// «حبر وذهب» — the own look of «ابن الشابرة»: the deep night-blue of its icon
/// (the ink of the manuscripts) with the gold of its titles, on a soft ivory
/// page by day and a deep ink page by night. Same calm shapes as the family
/// of apps, its own colours.
const kInkBlue = Color(0xFF1B3560);
const kInkNavy = Color(0xFF14284A);
const kLeafGold = Color(0xFFD9B866);

/// The colours of one calm look; the shapes are shared.
class _Calm {
  final Color bg, card, ink, accent, line, seed, brand, filledBg, filledFg, fab, fabFg, snack, sheet, popup;
  final Color container, containerHigh, containerHighest, outline, outlineVariant, onVariant, onContainer;
  const _Calm({
    required this.bg,
    required this.card,
    required this.ink,
    required this.accent,
    required this.line,
    required this.seed,
    required this.brand,
    required this.filledBg,
    required this.filledFg,
    required this.fab,
    required this.fabFg,
    required this.snack,
    required this.sheet,
    required this.popup,
    required this.container,
    required this.containerHigh,
    required this.containerHighest,
    required this.outline,
    required this.outlineVariant,
    required this.onVariant,
    required this.onContainer,
  });

  /// «هادئ»: the look of «تبيان القرآن».
  factory _Calm.tibyan(bool dark) => _Calm(
        bg: dark ? const Color(0xFF000000) : const Color(0xFFF2F2F7),
        card: dark ? const Color(0xFF1C1C1E) : Colors.white,
        ink: dark ? const Color(0xFFF2F2F2) : const Color(0xFF1F1B14),
        accent: dark ? kCalmLight : kCalmBrown,
        line: dark ? const Color(0xFF2C2C2E) : const Color(0x14000000),
        seed: const Color(0xFF8A7A5E),
        brand: dark ? const Color(0xFF3A2F22) : const Color(0xFF86643A),
        filledBg: dark ? const Color(0xFFF2F2F2).withValues(alpha: .94) : const Color(0xFF1F1B14).withValues(alpha: .92),
        filledFg: dark ? Colors.black : Colors.white,
        fab: dark ? kCalmLight : kCalmBrown,
        fabFg: dark ? Colors.black : Colors.white,
        snack: dark ? const Color(0xFF2C2C2E) : const Color(0xFF2A2318),
        sheet: dark ? const Color(0xFF1C1C1E) : const Color(0xFFF2F2F7),
        popup: dark ? const Color(0xF02C2C2E) : const Color(0xF7FFFFFF),
        container: dark ? const Color(0xFF111113) : const Color(0xFFEFEFF4),
        containerHigh: dark ? const Color(0xFF17171A) : const Color(0xFFEAEAEF),
        containerHighest: dark ? const Color(0xFF1E1E22) : const Color(0xFFE4E4EA),
        outline: dark ? const Color(0xFF6C6C70) : const Color(0xFF8E8E93),
        outlineVariant: dark ? const Color(0xFF3A3A3C) : const Color(0xFFD1D1D6),
        onVariant: dark ? const Color(0xFFB9B9BE) : const Color(0xFF5C5C61),
        onContainer: dark ? Colors.white : const Color(0xFF2A2318),
      );

  /// «حبر وذهب».
  factory _Calm.shabira(bool dark) => _Calm(
        bg: dark ? const Color(0xFF060A12) : const Color(0xFFF4F3EF),
        card: dark ? const Color(0xFF111827) : Colors.white,
        ink: dark ? const Color(0xFFEEF0F4) : const Color(0xFF141E33),
        accent: dark ? kLeafGold : kInkBlue,
        line: dark ? const Color(0xFF1F283A) : const Color(0x141B3560),
        seed: const Color(0xFF2B4A7A),
        brand: dark ? const Color(0xFF17223A) : kInkNavy,
        filledBg: dark ? kLeafGold : kInkNavy,
        filledFg: dark ? const Color(0xFF0B1220) : Colors.white,
        fab: dark ? kLeafGold : kInkNavy,
        fabFg: dark ? const Color(0xFF0B1220) : Colors.white,
        snack: dark ? const Color(0xFF1A2335) : const Color(0xFF14213A),
        sheet: dark ? const Color(0xFF111827) : const Color(0xFFF4F3EF),
        popup: dark ? const Color(0xF0182033) : const Color(0xF7FFFFFF),
        container: dark ? const Color(0xFF0B111D) : const Color(0xFFEEEDE7),
        containerHigh: dark ? const Color(0xFF101827) : const Color(0xFFE8E7E1),
        containerHighest: dark ? const Color(0xFF162033) : const Color(0xFFE2E1DA),
        outline: dark ? const Color(0xFF6B7489) : const Color(0xFF8A8F9C),
        outlineVariant: dark ? const Color(0xFF283146) : const Color(0xFFD6D5CE),
        onVariant: dark ? const Color(0xFFB6BDCB) : const Color(0xFF545B6A),
        onContainer: dark ? Colors.white : const Color(0xFF14213A),
      );
}

ThemeData _calmTheme(bool dark, String fontFamily, _Calm c) {
  final b = dark ? Brightness.dark : Brightness.light;
  final bg = c.bg;
  final cardColor = c.card;
  final ink = c.ink;
  final accent = c.accent;
  final line = c.line;
  final ui = TextStyle(fontFamily: kUiFont, color: ink);
  final scheme = ColorScheme.fromSeed(seedColor: c.seed, brightness: b).copyWith(
    primary: accent,
    secondary: kGold,
    surface: bg,
    onSurface: ink,
    surfaceContainerLowest: cardColor,
    surfaceContainerLow: cardColor,
    surfaceContainer: c.container,
    surfaceContainerHigh: c.containerHigh,
    surfaceContainerHighest: c.containerHighest,
    primaryContainer: accent.withValues(alpha: dark ? .30 : .16),
    onPrimaryContainer: c.onContainer,
    secondaryContainer: accent.withValues(alpha: dark ? .26 : .14),
    onSecondaryContainer: c.onContainer,
    outline: c.outline,
    outlineVariant: c.outlineVariant,
    onSurfaceVariant: c.onVariant,
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: fontFamily.isEmpty ? null : fontFamily,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    extensions: [BrandColors(brand: c.brand, calm: true)],
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: ui.copyWith(fontSize: 22, fontWeight: FontWeight.w800),
      toolbarTextStyle: ui,
      iconTheme: IconThemeData(color: ink),
      actionsIconTheme: IconThemeData(color: ink.withValues(alpha: .86)),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: cardColor,
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Corner.xl)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.popup,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: Colors.black.withValues(alpha: .22),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Corner.l)),
      textStyle: ui.copyWith(fontSize: 15.5, fontWeight: FontWeight.w600),
      menuPadding: const EdgeInsets.symmetric(vertical: 8),
    ),
    dialogTheme: DialogThemeData(
      surfaceTintColor: Colors.transparent,
      backgroundColor: cardColor,
      titleTextStyle: ui.copyWith(fontSize: 20, fontWeight: FontWeight.w800),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Corner.sheet)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      surfaceTintColor: Colors.transparent,
      backgroundColor: c.sheet,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Corner.sheet))),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Corner.m)),
      iconColor: accent,
      titleTextStyle: ui.copyWith(fontSize: 15.5, fontWeight: FontWeight.w600),
      subtitleTextStyle: ui.copyWith(fontSize: 12.5, color: ink.withValues(alpha: .6)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: cardColor,
      selectedColor: accent.withValues(alpha: dark ? .24 : .14),
      labelStyle: ui.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
      shape: StadiumBorder(side: BorderSide(color: line)),
      side: BorderSide(color: line),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: cardColor,
      hintStyle: ui.copyWith(color: ink.withValues(alpha: .45)),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(Corner.l), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Corner.l), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Corner.l), borderSide: BorderSide(color: accent, width: 1.6)),
    ),
    dividerTheme: DividerThemeData(color: line, space: 1, thickness: .6),
    tabBarTheme: TabBarThemeData(
      labelStyle: ui.copyWith(fontSize: 15, fontWeight: FontWeight.w800),
      unselectedLabelStyle: ui.copyWith(fontSize: 15, fontWeight: FontWeight.w500),
      labelColor: accent,
      unselectedLabelColor: ink.withValues(alpha: .55),
      indicatorColor: accent,
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.label,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: cardColor,
      indicatorColor: accent.withValues(alpha: .16),
      elevation: 3,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: const StadiumBorder(),
        minimumSize: const Size(64, 50),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        elevation: 0,
        backgroundColor: c.filledBg,
        foregroundColor: c.filledFg,
        textStyle: const TextStyle(fontFamily: kUiFont, fontSize: 15.5, fontWeight: FontWeight.w800),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        shape: const StadiumBorder(),
        minimumSize: const Size(64, 50),
        elevation: 1.5,
        shadowColor: Colors.black.withValues(alpha: .2),
        backgroundColor: dark ? Colors.white.withValues(alpha: .12) : Colors.white,
        foregroundColor: accent,
        textStyle: const TextStyle(fontFamily: kUiFont, fontSize: 15.5, fontWeight: FontWeight.w800),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: const StadiumBorder(),
        minimumSize: const Size(64, 48),
        backgroundColor: dark ? Colors.white.withValues(alpha: .08) : Colors.white,
        foregroundColor: dark ? Colors.white : c.onContainer,
        side: BorderSide(color: dark ? Colors.white12 : const Color(0x1F000000)),
        textStyle: const TextStyle(fontFamily: kUiFont, fontSize: 15.5, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accent,
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontFamily: kUiFont, fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: ink)),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: c.fab,
      foregroundColor: c.fabFg,
      shape: const CircleBorder(),
      elevation: 4,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.selected) ? accent : (dark ? Colors.white24 : const Color(0xFFE3E3E8))),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.snack,
      contentTextStyle: const TextStyle(fontFamily: kUiFont, color: Colors.white, fontSize: 15),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Corner.m)),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
  );
}

/// The beat of a button under the finger, as in «تبيان القرآن» and «منتقيات الشعر»:
/// it sinks a little, then springs back.
class Pulse extends StatefulWidget {
  final Widget child;
  final double low;
  const Pulse({super.key, required this.child, this.low = 0.96});
  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> {
  bool _down = false;
  void _set(bool v) {
    if (mounted && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(
          scale: _down ? widget.low : 1,
          duration: Duration(milliseconds: _down ? 90 : 460),
          curve: _down ? Curves.easeOut : Curves.elasticOut,
          child: widget.child,
        ),
      );
}

/// The dark brand colour of the palette, for the coloured cards (gold on it).
class BrandColors extends ThemeExtension<BrandColors> {
  final Color brand;

  /// The calm look («هادئ»): white cards and tinted icons instead of coloured blocks.
  final bool calm;
  const BrandColors({required this.brand, this.calm = false});
  @override
  BrandColors copyWith({Color? brand, bool? calm}) => BrandColors(brand: brand ?? this.brand, calm: calm ?? this.calm);
  @override
  BrandColors lerp(ThemeExtension<BrandColors>? other, double t) =>
      other is BrandColors ? BrandColors(brand: Color.lerp(brand, other.brand, t)!, calm: t < .5 ? calm : other.calm) : this;
}

/// The dark brand color of the current palette (cards, icon boxes).
Color brandColor(BuildContext context) => Theme.of(context).extension<BrandColors>()?.brand ?? kTealDark;

/// Whether the calm look is on.
bool isCalm(BuildContext context) => Theme.of(context).extension<BrandColors>()?.calm ?? false;

/// A white rounded card with a soft shadow, the one card of the calm look.
BoxDecoration calmCard(BuildContext context, {double radius = 24}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return BoxDecoration(
    color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
    borderRadius: BorderRadius.circular(radius),
    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? .25 : .05), blurRadius: 14, offset: const Offset(0, 4))],
  );
}

/// Kept for older call sites.
Color headerColor(BuildContext context, String palette) => brandColor(context);

/// Soft, harmonious colours for the small icon squares (as in «تبيان القرآن»):
/// muted, never loud, all of the same lightness.
class Tint {
  static const brown = Color(0xFF9A6B34);
  static const green = Color(0xFF4F8A68);
  static const blue = Color(0xFF527BA6);
  static const purple = Color(0xFF7A64A6);
  static const teal = Color(0xFF3E8A87);
  static const rose = Color(0xFFB0626E);
  static const orange = Color(0xFFC0813F);
  static const gray = Color(0xFF7C7F86);
}

/// The small rounded icon square of the calm look.
class SoftIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const SoftIcon(this.icon, this.color, {super.key, this.size = 40});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(size * .3),
          // The colour runs softly from light to deep, as in «تبيان القرآن».
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color.lerp(color, Colors.white, .26)!, color, Color.lerp(color, Colors.black, .10)!],
            stops: const [0, .55, 1],
          ),
          boxShadow: size >= 30
              ? [BoxShadow(color: color.withValues(alpha: .22), blurRadius: size * .2, offset: Offset(0, size * .07))]
              : null,
        ),
        child: Icon(icon, color: Colors.white, size: size * .55),
      );
}

/// One white rounded row: icon square, title, a grey line under it, and «›».
class SoftTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final EdgeInsetsGeometry margin;
  const SoftTile({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.margin = const EdgeInsets.fromLTRB(16, 6, 16, 6),
  });

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: margin,
      child: Pulse(
        low: .97,
        child: Material(
          color: Theme.of(context).cardTheme.color ?? Colors.white,
          borderRadius: BorderRadius.circular(Corner.l),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(children: [
                SoftIcon(icon, color),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontFamily: kUiFont, fontSize: 16, fontWeight: FontWeight.w700, color: ink, height: 1.35)),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: kUiFont, fontSize: 13, color: ink.withValues(alpha: .55))),
                    ],
                  ]),
                ),
                const SizedBox(width: 8),
                trailing ?? Icon(Icons.chevron_left_rounded, color: ink.withValues(alpha: .3), size: 24),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// The heading of a section: plain and bold, with «الكل» on the other side.
class SoftHeader extends StatelessWidget {
  final String text;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;
  const SoftHeader(this.text,
      {super.key, this.action, this.onAction, this.padding = const EdgeInsets.fromLTRB(20, 24, 12, 6)});

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Row(children: [
          Expanded(
            child: Text(text,
                style: TextStyle(
                    fontFamily: kUiFont,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.onSurface)),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              child: Text(action!),
            ),
        ]),
      );
}

/// Room under a page for the floating glass bar, so its last lines pass
/// under the bar and can still be read.
double barRoom(BuildContext context) => MediaQuery.paddingOf(context).bottom;

/// The soft colour nearest to a strong one (by hue), so old colours
/// become calm ones everywhere.
Color softOf(Color c) {
  const all = [Tint.brown, Tint.green, Tint.blue, Tint.purple, Tint.teal, Tint.rose, Tint.orange];
  final h = HSVColor.fromColor(c);
  if (h.saturation < .12) return Tint.gray;
  Color best = Tint.brown;
  var bestD = 999.0;
  for (final t in all) {
    final d0 = (HSVColor.fromColor(t).hue - h.hue).abs();
    final d = d0 > 180 ? 360 - d0 : d0;
    if (d < bestD) {
      bestD = d;
      best = t;
    }
  }
  return best;
}

/// A soft colour picked from an icon, so a list of rows gets varied, calm colours.
Color softForIcon(IconData icon) {
  const all = [Tint.brown, Tint.green, Tint.blue, Tint.purple, Tint.teal, Tint.rose, Tint.orange];
  return all[icon.codePoint % all.length];
}

/// On the website with «?store» in the address: no download buttons (for the store pictures).
final bool kStoreShots = Uri.base.queryParameters.containsKey('store');
