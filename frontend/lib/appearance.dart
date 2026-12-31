import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'design.dart';

/// Device preference, independent of the active clinician and server.
class Appearance extends InheritedWidget {
  const Appearance({
    super.key,
    required this.mode,
    required this.onChange,
    required super.child,
  });

  final ThemeMode mode;
  final Future<bool> Function(ThemeMode mode) onChange;
  static const _key = 'pref_dark_mode';

  static Future<ThemeMode> loadMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_key) == true) return ThemeMode.dark;
    } catch (_) {
      // Local storage can be unavailable in a restricted browser.
    }
    return ThemeMode.light;
  }

  static Future<bool> saveMode(ThemeMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.setBool(_key, mode == ThemeMode.dark);
    } catch (_) {
      return false;
    }
  }

  @override
  bool updateShouldNotify(Appearance oldWidget) => mode != oldWidget.mode;
}

/// The same accessible, full-row switch appears on both Settings screens.
class AppearanceSetting extends StatelessWidget {
  const AppearanceSetting({super.key});

  @override
  Widget build(BuildContext context) {
    final preference = context.dependOnInheritedWidgetOfExactType<Appearance>();
    final dark = preference == null
        ? context.palette.isDark
        : preference.mode == ThemeMode.dark;
    final palette = context.palette;
    return DecoratedBox(
      decoration: palette.panel,
      child: Material(
        type: MaterialType.transparency,
        borderRadius: Sentry.panelRadius,
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
              child: Semantics(
                header: true,
                child: Text('Appearance', style: palette.section),
              ),
            ),
            Builder(
              builder: (tile) => SwitchListTile(
                contentPadding: const EdgeInsets.fromLTRB(20, 2, 14, 10),
                secondary: DecoratedBox(
                  decoration: BoxDecoration(
                    color: palette.rose,
                    borderRadius: Sentry.radius,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Icon(
                      dark
                          ? Icons.dark_mode_rounded
                          : Icons.light_mode_outlined,
                      color: dark ? palette.gold : palette.wine,
                      size: 21,
                    ),
                  ),
                ),
                title: Text(
                  'Dark mode',
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Applies to this device',
                  style: TextStyle(color: palette.secondary, fontSize: 13),
                ),
                activeThumbColor: palette.brand,
                activeTrackColor: palette.rose,
                value: dark,
                onChanged: preference == null
                    ? null
                    : (value) async {
                        SentryMotion.select(tile);
                        ThemeReveal.start(tile);
                        final mode = value ? ThemeMode.dark : ThemeMode.light;
                        final saved = await preference.onChange(mode);
                        if (saved || !context.mounted) return;
                        final current = context
                            .getInheritedWidgetOfExactType<Appearance>();
                        if (current?.mode != mode) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Theme changed, but the preference could not be saved on this device.',
                            ),
                          ),
                        );
                      },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Reveal the new theme through the previous frame without duplicating the
/// navigator or its forms. The frame lives in memory for one animation.
class ThemeReveal extends StatefulWidget {
  const ThemeReveal({super.key, required this.child});
  final Widget child;

  static void start(BuildContext tile) {
    tile.findAncestorStateOfType<_ThemeRevealState>()?._start(tile);
  }

  @override
  State<ThemeReveal> createState() => _ThemeRevealState();
}

class _ThemeRevealState extends State<ThemeReveal>
    with SingleTickerProviderStateMixin {
  final _boundary = GlobalKey();
  late final _progress =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 380),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) _clear();
      });
  ui.Image? _previous;
  Offset _origin = Offset.zero;
  Size _size = Size.zero;

  void _clear() {
    if (_previous == null) return;
    _previous!.dispose();
    setState(() => _previous = null);
  }

  void _start(BuildContext tile) {
    _progress.stop();
    _clear();
    if (MediaQuery.disableAnimationsOf(tile) ||
        MediaQuery.highContrastOf(tile)) {
      return;
    }
    final screen = _boundary.currentContext?.findRenderObject();
    final row = tile.findRenderObject();
    if (screen is! RenderRepaintBoundary ||
        row is! RenderBox ||
        !screen.hasSize ||
        !row.hasSize ||
        screen.size.isEmpty) {
      return;
    }

    final rtl = Directionality.of(tile) == TextDirection.rtl;
    final anchor = Offset(
      rtl ? 43.0 : row.size.width - 43,
      row.size.height / 2 - 4,
    );
    _origin = row.localToGlobal(anchor, ancestor: screen);
    _size = screen.size;
    // Cap the transient frame on high-DPI desktop and phone displays.
    final ratio = math.min(
      MediaQuery.devicePixelRatioOf(tile),
      math.min(2.0, math.sqrt(3000000 / (_size.width * _size.height))),
    );
    try {
      _previous = screen.toImageSync(pixelRatio: ratio);
    } catch (_) {
      // A renderer without capture support still gets the normal theme change.
      return;
    }
    setState(() {});
    _progress.forward(from: 0);
  }

  @override
  void dispose() {
    _progress.dispose();
    _previous?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(key: _boundary, child: widget.child),
      if (_previous != null && !MediaQuery.disableAnimationsOf(context))
        IgnorePointer(
          child: CustomPaint(
            painter: _ThemeWipe(_previous!, _origin, _size, _progress),
          ),
        ),
    ],
  );
}

class _ThemeWipe extends CustomPainter {
  _ThemeWipe(this.frame, this.origin, this.originalSize, this.progress)
    : super(repaint: progress);
  final ui.Image frame;
  final Offset origin;
  final Size originalSize;
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (originalSize != size || progress.isCompleted) return;
    final dx = math.max(origin.dx, size.width - origin.dx);
    final dy = math.max(origin.dy, size.height - origin.dy);
    final radius =
        Offset(dx, dy).distance *
        Curves.easeInOutCubic.transform(progress.value);
    final bounds = Offset.zero & size;
    final mask = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(bounds)
      ..addOval(Rect.fromCircle(center: origin, radius: radius));
    canvas.save();
    canvas.clipPath(mask);
    canvas.drawImageRect(
      frame,
      Rect.fromLTWH(0, 0, frame.width.toDouble(), frame.height.toDouble()),
      bounds,
      Paint(),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ThemeWipe old) => old.frame != frame;
}
