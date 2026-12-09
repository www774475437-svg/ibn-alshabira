import '../widgets/common.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/repository.dart';
import '../theme.dart';
import 'home_shell.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> with SingleTickerProviderStateMixin {
  final _controller = PageController();
  late final AnimationController _intro =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..forward();
  int _page = 0;

  static const _pages = [
    (
      Icons.menu_book_rounded,
      'مرحباً بك في «ابن الشابرة»',
      'تطبيق يجمع أجوبة ومقالات وكتب ورسائل الشيخ قايد بن غانم الشابرة حفظه الله.',
    ),
    (
      Icons.search_rounded,
      'ابحث عن أي مسألة',
      'اكتب كلمة واحدة، فتظهر لك الأجوبة المتعلقة بها، مرتّبة على أبواب العقيدة والفقه والآداب.',
    ),
    (
      Icons.forum_outlined,
      'اسأل الشيخ',
      'أرسل سؤالك من داخل التطبيق، ويصلك جواب الشيخ في محادثة خاصة بك.',
    ),
    (
      Icons.auto_stories_outlined,
      'المصحف والأذكار',
      'مصحف المدينة كاملاً و«مختصر الأذكار» للشيخ، يعملان بلا إنترنت.',
    ),
  ];

  @override
  void dispose() {
    _intro.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _finish() {
    Repository.instance.setOnboarded();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const HomeShell()),
    );
  }

  /// The logo: the gold ring is drawn first, then the logo fades in with a glow.
  Widget _logo() => AnimatedBuilder(
        animation: _intro,
        builder: (context, _) {
          final ring = Curves.easeOutCubic.transform(_intro.value.clamp(0.0, 0.6) / 0.6);
          final show = Curves.easeOut.transform(((_intro.value - 0.35) / 0.65).clamp(0.0, 1.0));
          return SizedBox(
            width: 210,
            height: 210,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 170 + 30 * show,
                  height: 170 + 30 * show,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: Colors.black.withValues(alpha: 0.12 * show), blurRadius: 40, offset: const Offset(0, 14)),
                    ],
                  ),
                ),
                CustomPaint(size: const Size(196, 196), painter: _RingPainter(ring)),
                Opacity(
                  opacity: show,
                  child: Transform.scale(
                    scale: 0.85 + 0.15 * show,
                    child: ClipOval(child: AppLogo(size: 168)),
                  ),
                ),
              ],
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final last = _page == _pages.length - 1;
    return Scaffold(
      body: Container(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: Stack(
          children: [
            SafeArea(
              child: Column(
                children: [
                  Align(
                    alignment: AlignmentDirectional.topEnd,
                    child: TextButton(
                      onPressed: _finish,
                      child: Text('تخطّي', style: TextStyle(color: Pal.muted(context))),
                    ),
                  ),
                  Expanded(
                    child: PageView.builder(
                      controller: _controller,
                      itemCount: _pages.length,
                      onPageChanged: (i) => setState(() => _page = i),
                      itemBuilder: (context, i) {
                        final p = _pages[i];
                        return Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (i == 0)
                                _logo()
                              else
                                TweenAnimationBuilder<double>(
                                  key: ValueKey(i),
                                  tween: Tween(begin: 0.6, end: 1),
                                  duration: const Duration(milliseconds: 500),
                                  curve: Curves.easeOutBack,
                                  builder: (context, v, child) => Transform.scale(scale: v, child: child),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(40),
                                      boxShadow: [
                                        BoxShadow(color: Tint.brown.withValues(alpha: 0.25), blurRadius: 30, offset: const Offset(0, 12)),
                                      ],
                                    ),
                                    child: SoftIcon(p.$1, const [Tint.brown, Tint.green, Tint.blue, Tint.purple, Tint.teal][i % 5], size: 130),
                                  ),
                                ),
                              const SizedBox(height: 40),
                              Text(p.$2,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      fontFamily: 'Tajawal',
                                      color: Pal.ink(context),
                                      fontSize: 27,
                                      fontWeight: FontWeight.w800)),
                              const SizedBox(height: 16),
                              Text(p.$3,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Pal.muted(context), fontSize: 17, height: 1.8)),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      _pages.length,
                      (i) => AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: i == _page ? 26 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: i == _page ? Pal.accent(context) : Pal.ink(context).withValues(alpha: .15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: FilledButton(
                        onPressed: last
                            ? _finish
                            : () => _controller.nextPage(
                                  duration: const Duration(milliseconds: 350),
                                  curve: Curves.easeOutCubic,
                                ),
                        child: Text(last ? 'ابدأ' : 'التالي',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The gold ring around the logo, drawn as an arc that closes.
class _RingPainter extends CustomPainter {
  final double t;
  _RingPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = kCalmLight
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Offset.zero & size, -math.pi / 2, 2 * math.pi * t, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.t != t;
}
