import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'db/local_db.dart';
import 'design.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.showOnboarding = false});
  final bool showOnboarding;
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 2500);
  late final _progress = AnimationController(
    vsync: this,
    duration: _duration,
    animationBehavior: AnimationBehavior.preserve,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final session = LocalDb.instance.restoreSession();
      if (!kIsWeb) {
        SystemSound.play(SystemSoundType.click);
        await _progress.forward();
      }
      final signedIn = await session;
      if (!mounted) return;
      Navigator.pushReplacementNamed(
        context,
        signedIn
            ? '/dashboard'
            : widget.showOnboarding
            ? '/onboarding'
            : '/login',
      );
    });
  }

  @override
  void dispose() {
    if (!kIsWeb) _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: _MobileSplash._bg,
        ),
        child: _MobileSplash(
          timeline: MediaQuery.disableAnimationsOf(context)
              ? const AlwaysStoppedAnimation<double>(1)
              : _progress,
        ),
      );
    }
    return Scaffold(
      backgroundColor: context.palette.tone(
        Sentry.wine,
        const Color(0xFF231822),
      ),
      body: const SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                EnamelStudy(size: 132),
                SizedBox(height: 16),
                Text(
                  'Saveetha Oral Sentry',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: 10),
                Text(
                  'Saveetha Dental College & Hospital',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white),
                ),
                SizedBox(height: 24),
                SizedBox(
                  width: 44,
                  child: EqualizerBars(
                    color: Sentry.champagne,
                    semanticsLabel: 'Checking sign-in',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MobileSplash extends StatelessWidget {
  const _MobileSplash({required this.timeline});

  final Animation<double> timeline;

  // Preserve the original stagger within the mobile splash duration.
  Animation<double> _phase(double start, double end, Curve curve) =>
      timeline.drive(CurveTween(curve: Interval(start, end, curve: curve)));

  Animation<double> get _arcSweep => _phase(0, .474, Curves.easeInOutCubic);
  Animation<double> get _arcFade => _phase(0, .085, Curves.easeIn);
  Animation<double> get _logoFade => _phase(.237, .474, Curves.easeOut);
  Animation<double> get _logoScale => _phase(
    .237,
    .474,
    Curves.easeOutCubic,
  ).drive(Tween(begin: .88, end: 1.0));
  Animation<double> get _titleFade => _phase(.395, .598, Curves.easeOut);
  Animation<Offset> get _titleSlide => _phase(
    .395,
    .598,
    Curves.easeOutCubic,
  ).drive(Tween(begin: const Offset(0, .04), end: Offset.zero));
  Animation<double> get _subtitleFade => _phase(.524, .69, Curves.easeOut);
  Animation<double> get _tagFade => _phase(.634, .763, Curves.easeOut);
  Animation<double> get _breatheOpacity =>
      _phase(.50, 1, Curves.easeInOutSine).drive(Tween(begin: .60, end: 1.0));

  // ── Palette ───────────────────────────────────────────────────────────────
  static const Color _bg = Color(0xFF120508); // near-black maroon
  static const Color _surface = Color(0xFF1E0A10); // lifted card surface
  static const Color _maroon = Color(0xFF7B1E3A); // brand maroon
  static const Color _gold = Color(0xFFC9A84C); // warm gold
  static const Color _ivory = Color(0xFFF5EDE0); // warm white
  static const Color _muted = Color(0xFFD5BBBC); // muted text

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          _buildBackground(),
          LayoutBuilder(
            builder: (context, bounds) {
              return FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: math.max(360.0, bounds.maxWidth),
                  height: math.max(600.0, bounds.maxHeight),
                  child: _buildMainContent(),
                ),
              );
            },
          ),
          _buildProgressLine(),
          _buildVersionMark(),
        ],
      ),
    );
  }

  // ── Subtle radial background ───────────────────────────────────────────────
  Widget _buildBackground() {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.3),
          radius: 1.1,
          colors: [Color(0xFF2B0D18), _bg],
          stops: [0.0, 1.0],
        ),
      ),
    );
  }

  // ── Centre column ──────────────────────────────────────────────────────────
  Widget _buildMainContent() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 40),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Spacer(flex: 3),

          // Logo + precision arc
          _buildLogoWithArc(),

          const SizedBox(height: 52),

          // App name
          FadeTransition(
            opacity: _titleFade,
            child: SlideTransition(
              position: _titleSlide,
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  "Oral Ulcer AI",
                  style: TextStyle(
                    color: _ivory,
                    fontSize: 36,
                    fontWeight: FontWeight.w300,
                    letterSpacing: 5.0,
                    height: 1.0,
                  ),
                ),
              ),
            ),
          ),

          // Gold divider rule
          FadeTransition(
            opacity: _subtitleFade,
            child: Container(
              width: 32,
              height: 1,
              color: _gold.withAlpha((255 * 0.7).round()),
              margin: const EdgeInsets.symmetric(vertical: 16),
            ),
          ),

          // Institution name
          FadeTransition(
            opacity: _subtitleFade,
            child: const Text(
              "Saveetha Dental College & Hospital",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFFD7C1C5),
                fontSize: 13,
                fontWeight: FontWeight.w400,
                letterSpacing: 1.8,
                height: 1.6,
              ),
            ),
          ),

          const Spacer(flex: 3),

          const EqualizerBars(
            color: Sentry.champagne,
            semanticsLabel: 'Opening Oral Sentry',
            width: 38,
          ),
          const SizedBox(height: 18),
          // Bottom tag line
          FadeTransition(
            opacity: _tagFade,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 18,
                    height: 0.6,
                    color: _gold.withAlpha((255 * 0.5).round()),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    "CLINICAL DECISION SUPPORT",
                    style: TextStyle(
                      color: _gold.withAlpha((255 * 0.75).round()),
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 3.4,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 18,
                    height: 0.6,
                    color: _gold.withAlpha((255 * 0.5).round()),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 60),
        ],
      ),
    );
  }

  // ── Logo circle + sweeping arc ─────────────────────────────────────────────
  Widget _buildLogoWithArc() {
    const double sz = 180;

    return SizedBox(
      width: sz + 36,
      height: sz + 36,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Precision sweeping arc (the signature animation)
          AnimatedBuilder(
            animation: timeline,
            builder: (context, _) => Opacity(
              opacity: _arcFade.value * _breatheOpacity.value,
              child: CustomPaint(
                size: const Size(sz + 36, sz + 36),
                painter: _PrecisionArcPainter(
                  sweep: _arcSweep.value,
                  color: _gold,
                ),
              ),
            ),
          ),

          // Thin inner ring (static, appears with logo)
          FadeTransition(
            opacity: _logoFade,
            child: Container(
              width: sz + 2,
              height: sz + 2,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: _maroon.withAlpha((255 * 0.4).round()),
                  width: 0.8,
                ),
              ),
            ),
          ),

          // Logo card
          FadeTransition(
            opacity: _logoFade,
            child: ScaleTransition(
              scale: _logoScale,
              child: Container(
                width: sz,
                height: sz,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _surface,
                  boxShadow: [
                    BoxShadow(
                      color: _maroon.withAlpha((255 * 0.35).round()),
                      blurRadius: 40,
                      spreadRadius: 0,
                      offset: const Offset(0, 12),
                    ),
                    BoxShadow(
                      color: Colors.black.withAlpha((255 * 0.55).round()),
                      blurRadius: 24,
                      spreadRadius: -4,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: ClipOval(
                  child: _ShimmerOverlay(
                    timeline: timeline,
                    child: Image.asset(
                      'assets/images/premium_medical_logo.png',
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Thin gold progress line ────────────────────────────────────────────────
  Widget _buildProgressLine() {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: SizedBox(
        height: 2,
        child: AnimatedBuilder(
          animation: timeline,
          builder: (context, child) => FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: Curves.easeInOut.transform(timeline.value),
            child: child,
          ),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  _gold.withAlpha((255 * 0.0).round()),
                  _gold.withAlpha((255 * 0.85).round()),
                  _gold,
                ],
                stops: const [0.0, 0.4, 1.0],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Top-right version label ────────────────────────────────────────────────
  Widget _buildVersionMark() {
    return Positioned(
      top: 54,
      right: 28,
      child: FadeTransition(
        opacity: _tagFade,
        child: Text(
          "v2.0",
          style: TextStyle(
            color: _muted.withAlpha((255 * 0.45).round()),
            fontSize: 10,
            letterSpacing: 1.5,
            fontWeight: FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  PRECISION ARC PAINTER
//  Draws a sweeping arc with:
//   • fading tail that brightens toward the head
//   • glowing leading-edge dot
//   • cardinal tick marks + 45° dot markers for a clinical instrument feel
// ══════════════════════════════════════════════════════════════════════════════

class _PrecisionArcPainter extends CustomPainter {
  final double sweep; // 0.0 → 1.0
  final Color color;

  const _PrecisionArcPainter({required this.sweep, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 2;

    // ── Cardinal tick marks (12, 3, 6, 9 o'clock) ────────────────────────
    final tickPaint = Paint()
      ..color = color.withAlpha((255 * 0.20).round())
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < 4; i++) {
      final angle = (i / 4) * 2 * math.pi - math.pi / 2;
      final inner = Offset(
        center.dx + math.cos(angle) * (radius - 8),
        center.dy + math.sin(angle) * (radius - 8),
      );
      final outer = Offset(
        center.dx + math.cos(angle) * radius,
        center.dy + math.sin(angle) * radius,
      );
      canvas.drawLine(inner, outer, tickPaint);
    }

    // ── Small dots at 45° positions ───────────────────────────────────────
    final dotPaint = Paint()..color = color.withAlpha((255 * 0.13).round());
    for (int i = 0; i < 8; i++) {
      if (i % 2 == 0) continue; // skip cardinal positions
      final angle = (i / 8) * 2 * math.pi - math.pi / 2;
      canvas.drawCircle(
        Offset(
          center.dx + math.cos(angle) * radius,
          center.dy + math.sin(angle) * radius,
        ),
        1.2,
        dotPaint,
      );
    }

    if (sweep <= 0) return;

    // ── Sweeping arc with gradient fade tail ──────────────────────────────
    const startAngle = -math.pi / 2;
    final arcRect = Rect.fromCircle(center: center, radius: radius);
    const segments = 64;

    for (int i = 0; i < segments; i++) {
      final t0 = i / segments;
      final t1 = (i + 1) / segments;
      if (t1 > sweep) break;

      // Opacity: near-zero at tail, full at head
      final relPos = t0 / sweep;
      final opacity = relPos < 0.30
          ? (relPos / 0.30) * 0.55
          : 0.55 + ((relPos - 0.30) / 0.70) * 0.45;

      canvas.drawArc(
        arcRect,
        startAngle + t0 * 2 * math.pi,
        (t1 - t0) * 2 * math.pi + 0.003,
        false,
        Paint()
          ..color = color.withAlpha((255 * (opacity.clamp(0.0, 1.0))).round())
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.butt,
      );
    }

    // ── Leading-edge glow + bright dot ────────────────────────────────────
    final headAngle = startAngle + sweep * 2 * math.pi;
    final headPos = Offset(
      center.dx + math.cos(headAngle) * radius,
      center.dy + math.sin(headAngle) * radius,
    );

    // Outer soft glow
    canvas.drawCircle(
      headPos,
      8,
      Paint()..color = color.withAlpha((255 * 0.10).round()),
    );
    // Mid glow
    canvas.drawCircle(
      headPos,
      4.5,
      Paint()..color = color.withAlpha((255 * 0.22).round()),
    );
    // Bright core dot
    canvas.drawCircle(headPos, 2.6, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PrecisionArcPainter old) =>
      old.sweep != sweep || old.color != color;
}

class _ShimmerOverlay extends StatelessWidget {
  const _ShimmerOverlay({required this.timeline, required this.child});
  final Animation<double> timeline;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return AnimatedBuilder(
      animation: timeline,
      child: child,
      builder: (context, child) {
        final slide = (timeline.value * 3800 / 2200) % 1;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment(-2.0 + 3.0 * slide, -1.0),
              end: Alignment(-1.0 + 3.0 * slide, 1.0),
              colors: [
                Colors.transparent,
                const Color(0xFFC9A84C).withAlpha((255 * 0.15).round()),
                const Color(
                  0xFFC9A84C,
                ).withAlpha((255 * 0.75).round()), // Gold shimmer
                const Color(0xFFC9A84C).withAlpha((255 * 0.15).round()),
                Colors.transparent,
              ],
              stops: const [0.0, 0.35, 0.5, 0.65, 1.0],
            ).createShader(bounds);
          },
          child: child,
        );
      },
    );
  }
}
