import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme.dart';

/// The two kinds of glass, as in Apple's guidance:
/// [regular] blurs and evens out what is behind it so text and icons on it
/// stay clear (bars, menus); [clear] lets more of the page show through and
/// is only for glass that floats over pictures or video.
enum GlassKind { regular, clear }

/// «الزجاج السائل» of the app — one glass for the floating controls only
/// (the bottom bar and its round buttons), never for the reading pages:
/// articles, fatwas and books keep their plain, solid pages.
///
/// Layers, from the back: a soft shadow that lifts it off the page, a blur
/// that also deepens the colours behind it a little (so it never looks
/// washed out), a light tinted fill with a gentle shine at the top, and a
/// thin rim of light that is brighter at the top edge and glints again at
/// the bottom, like the edge of real glass.
///
/// When the phone asks for higher contrast, the glass becomes a solid card.
class LiquidGlass extends StatelessWidget {
  final double? width, height;
  final BorderRadius borderRadius;
  final GlassKind kind;

  /// A faint colour mixed into the glass (the accent, for selected things).
  final Color? tint;
  final Widget child;

  const LiquidGlass({
    super.key,
    this.width,
    this.height,
    required this.borderRadius,
    this.kind = GlassKind.regular,
    this.tint,
    required this.child,
  });

  /// Deepens the colours seen through the glass (saturation 1.5).
  static const _vivid = ColorFilter.matrix(<double>[
    1.393, -0.357, -0.036, 0, 0, //
    -0.107, 1.143, -0.036, 0, 0, //
    -0.107, -0.357, 1.464, 0, 0, //
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final solid = MediaQuery.highContrastOf(context);
    final card = Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface;
    final clear = kind == GlassKind.clear;

    // The body of the glass: the card colour of the palette, see-through.
    var base = card;
    if (tint != null) base = Color.lerp(base, tint, dark ? .10 : .05)!;
    final a = solid ? 1.0 : (clear ? (dark ? .34 : .40) : (dark ? .70 : .66));
    final shine = Colors.white.withValues(alpha: solid ? 0 : (dark ? .07 : .30));
    final top = Color.alphaBlend(shine, base.withValues(alpha: a));
    final mid = base.withValues(alpha: a * .92);
    final low = base.withValues(alpha: a);

    Widget body = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, mid, low],
          stops: const [0, .48, 1],
        ),
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
    body = CustomPaint(foregroundPainter: _Rim(borderRadius, dark, solid), child: body);
    if (!solid) {
      body = BackdropFilter(
        filter: ui.ImageFilter.compose(
          outer: _vivid,
          inner: ui.ImageFilter.blur(sigmaX: clear ? 12 : 24, sigmaY: clear ? 12 : 24),
        ),
        child: body,
      );
    }

    return RepaintBoundary(
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: [
            // A wide, soft shadow that lifts the glass off the page…
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? .38 : .10),
              blurRadius: 28,
              spreadRadius: -2,
              offset: const Offset(0, 12),
            ),
            // …and a short one where it «touches» it.
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? .20 : .05),
              blurRadius: 3,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: ClipRRect(borderRadius: borderRadius, child: body),
      ),
    );
  }
}

/// The thin rim of light around the glass.
class _Rim extends CustomPainter {
  final BorderRadius radius;
  final bool dark, solid;
  const _Rim(this.radius, this.dark, this.solid);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rr = radius.toRRect(rect).deflate(.5);
    final w = Colors.white;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: solid
            ? [w.withValues(alpha: dark ? .16 : 0), w.withValues(alpha: dark ? .16 : 0)]
            : [
                w.withValues(alpha: dark ? .30 : .95),
                w.withValues(alpha: dark ? .06 : .35),
                w.withValues(alpha: dark ? .14 : .70),
              ],
        stops: solid ? null : const [0, .55, 1],
      ).createShader(rect);
    canvas.drawRRect(rr, paint);
    // In the light look a whisper of a dark edge keeps the glass apart from white pages.
    if (!dark) {
      canvas.drawRRect(
        rr.inflate(.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .6
          ..color = Colors.black.withValues(alpha: solid ? .12 : .06),
      );
    }
  }

  @override
  bool shouldRepaint(_Rim old) => old.dark != dark || old.solid != solid || old.radius != radius;
}

/// The selected «lens» inside the bar: a drop of the accent colour with its
/// own small rim of light.
BoxDecoration glassLens(BuildContext context, {double glow = 0}) {
  final dark = Pal.dark(context);
  final accent = Pal.accent(context);
  final solid = MediaQuery.highContrastOf(context);
  return BoxDecoration(
    borderRadius: BorderRadius.circular(Corner.pill),
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        accent.withValues(alpha: solid ? .26 : (dark ? .24 : .15)),
        accent.withValues(alpha: solid ? .22 : (dark ? .16 : .10)),
      ],
    ),
    border: Border.all(color: Colors.white.withValues(alpha: dark ? .10 : .55), width: .8),
    boxShadow: [if (glow > 0) BoxShadow(color: accent.withValues(alpha: .22 * glow), blurRadius: 18)],
  );
}
