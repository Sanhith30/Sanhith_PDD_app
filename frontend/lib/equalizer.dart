import 'dart:math' as math;
import 'package:flutter/material.dart';

/// An indeterminate activity indicator. Never represents a measured score.
class EqualizerBars extends StatefulWidget {
  const EqualizerBars({
    super.key,
    this.color,
    this.semanticsLabel = 'Loading',
    this.width = 44,
  });

  final Color? color;
  final String semanticsLabel;
  final double width;

  @override
  State<EqualizerBars> createState() => _EqualizerBarsState();
}

class _EqualizerBarsState extends State<EqualizerBars>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _clock.stop();
      _clock.value = .12;
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.semanticsLabel,
    child: RepaintBoundary(
      child: SizedBox(
        width: widget.width,
        height: widget.width * .72,
        child: CustomPaint(
          painter: _BarsPainter(
            _clock,
            widget.color ?? Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
    ),
  );
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.clock, this.color) : super(repaint: clock);
  final Animation<double> clock;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final width = math.min(size.width, size.height * 1.4);
    final height = math.min(size.height, width);
    final center = size.center(Offset.zero);
    final paint = Paint()..color = color;
    for (int i = 0; i < 5; i++) {
      final wave = .5 + .5 * math.cos(2 * math.pi * (clock.value - i * .16));
      final bar = Rect.fromCenter(
        center: center.translate((i - 2) * width * .208, 0),
        width: width * .114,
        height: height * (.26 + .71 * wave),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(bar, Radius.circular(width / 12)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      clock != old.clock || color != old.color;
}

/// Keep Flutter's pull gesture and refresh lifecycle, including cancellation.
class EqualizerRefresh extends StatefulWidget {
  const EqualizerRefresh({
    super.key,
    required this.child,
    required this.onRefresh,
  });
  final Widget child;
  final Future<void> Function() onRefresh;

  @override
  State<EqualizerRefresh> createState() => _EqualizerRefreshState();
}

class _EqualizerRefreshState extends State<EqualizerRefresh> {
  RefreshIndicatorStatus? _status;
  @override
  Widget build(BuildContext context) {
    final dragging = _status == RefreshIndicatorStatus.drag;
    final busy =
        _status == RefreshIndicatorStatus.refresh ||
        _status == RefreshIndicatorStatus.snap;
    return Stack(
      fit: StackFit.expand,
      children: [
        RefreshIndicator.noSpinner(
          onRefresh: widget.onRefresh,
          onStatusChange: (status) {
            if (mounted) setState(() => _status = status);
          },
          child: widget.child,
        ),
        if (busy || dragging || _status == RefreshIndicatorStatus.armed)
          Positioned(
            top: 10,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: SafeArea(
                bottom: false,
                child: Center(
                  child: Material(
                    color: Theme.of(context).colorScheme.surface,
                    elevation: 3,
                    shape: const StadiumBorder(),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 17,
                        vertical: 9,
                      ),
                      child: Opacity(
                        opacity: dragging ? .45 : 1,
                        child: EqualizerBars(
                          width: 32,
                          semanticsLabel: busy
                              ? 'Refreshing'
                              : dragging
                              ? 'Pull to refresh'
                              : 'Release to refresh',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
