import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'design.dart';

/// Both authentication routes use the same reversible two-panel card.
class AuthCard extends StatelessWidget {
  const AuthCard({
    super.key,
    required this.signingIn,
    required this.onSwitch,
    required this.form,
  });

  final bool signingIn;
  final VoidCallback? onSwitch;
  final Widget form;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 420);
    return Scaffold(
      backgroundColor: palette.paper,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, size) {
            final wide = size.maxWidth >= 780 && scale <= 1.4;
            final margin = wide ? 28.0 : (size.maxWidth < 360 ? 10.0 : 16.0);
            final panel = _Invitation(
              signingIn: signingIn,
              onSwitch: onSwitch,
              wide: wide,
            );
            final fields = TweenAnimationBuilder<double>(
              key: ValueKey(signingIn),
              duration: duration,
              tween: Tween(begin: 0, end: 1),
              curve: const Interval(.25, 1, curve: Curves.easeOut),
              builder: (context, opacity, child) =>
                  Opacity(opacity: opacity, child: child),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: wide ? 32 : 16,
                  vertical: wide ? 38 : 26,
                ),
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 354),
                    child: form,
                  ),
                ),
              ),
            );
            final panels = wide
                ? Stack(
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: 564 * scale.clamp(1, 1.4),
                        ),
                        child: Align(
                          alignment: signingIn
                              ? Alignment.centerLeft
                              : Alignment.centerRight,
                          child: FractionallySizedBox(
                            widthFactor: .5,
                            child: fields,
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: AnimatedAlign(
                          duration: duration,
                          curve: Curves.easeInOutCubic,
                          alignment: signingIn
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: .5,
                            heightFactor: 1,
                            child: panel,
                          ),
                        ),
                      ),
                    ],
                  )
                : TweenAnimationBuilder<double>(
                    duration: duration,
                    curve: Curves.easeInOutCubic,
                    tween: Tween(end: signingIn ? 0 : 1),
                    child: panel,
                    builder: (context, progress, child) => _SlidingColumn(
                      progress: progress,
                      fields: fields,
                      panel: child!,
                    ),
                  );
            return Center(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.all(margin),
                child: Container(
                  width: wide ? 1000 : 490,
                  padding: EdgeInsets.all(wide ? 10 : 7),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(wide ? 34 : 27),
                    boxShadow: [
                      BoxShadow(
                        color: palette.tone(
                          const Color(0x1A452334),
                          Colors.black38,
                        ),
                        blurRadius: 54,
                        offset: const Offset(0, 20),
                      ),
                      BoxShadow(
                        color: palette.tone(
                          const Color(0x08452334),
                          Colors.black12,
                        ),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: duration == Duration.zero
                      ? panels
                      : AnimatedSize(
                          duration: duration,
                          curve: Curves.easeInOutCubic,
                          child: panels,
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The banner travels the full height of the form, including validation text.
/// Let Flutter lay out both children at their natural heights before moving them.
class _SlidingColumn extends MultiChildRenderObjectWidget {
  _SlidingColumn({
    required this.progress,
    required Widget fields,
    required Widget panel,
  }) : super(children: [fields, panel]);

  final double progress;

  @override
  _SlidingLayout createRenderObject(BuildContext context) =>
      _SlidingLayout(progress);

  @override
  void updateRenderObject(BuildContext context, _SlidingLayout renderObject) {
    renderObject.progress = progress;
  }
}

class _SlidingLayout extends RenderFlex {
  _SlidingLayout(this._progress)
    : super(
        direction: Axis.vertical,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
      );

  double _progress;

  set progress(double value) {
    if (value == _progress) return;
    _progress = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    super.performLayout();
    final fields = firstChild!;
    final panel = lastChild!;
    (fields.parentData! as FlexParentData).offset = Offset(
      0,
      panel.size.height * _progress,
    );
    (panel.parentData! as FlexParentData).offset = Offset(
      0,
      fields.size.height * (1 - _progress),
    );
  }
}

class _Invitation extends StatelessWidget {
  const _Invitation({
    required this.signingIn,
    required this.onSwitch,
    required this.wide,
  });

  final bool signingIn;
  final VoidCallback? onSwitch;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final artwork = EnamelStudy(step: signingIn ? 0 : 1);
    final invitation = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          signingIn
              ? (wide ? 'New to Oral Sentry?' : 'New here?')
              : 'Welcome back',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: wide ? 30 : 19,
            color: Colors.white,
            height: 1.17,
            letterSpacing: -.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        SizedBox(height: wide ? 12 : 7),
        Text(
          wide
              ? (signingIn
                    ? 'Create a clinician account to record oral screenings and track patient visits.'
                    : 'Sign in to review patient records and oral screening reports.')
              : (signingIn
                    ? 'Register to start screening patients.'
                    : 'Sign in to review patient records.'),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: const Color(0xFFFFEAF0),
            fontSize: wide ? 16 : 13.5,
            height: wide ? 1.5 : 1.35,
          ),
        ),
        SizedBox(height: wide ? 26 : 13),
        PressSurface(
          child: OutlinedButton(
            onPressed: onSwitch,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Color(0xD9FFFFFF)),
              minimumSize: Size(wide ? 174 : 126, 48),
              shape: const RoundedRectangleBorder(borderRadius: Sentry.radius),
              textStyle: TextStyle(
                fontSize: wide ? 16 : 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Text(
              signingIn ? 'Sign up' : 'Sign in',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(wide ? 25 : 21),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Sentry.wine,
          image: DecorationImage(
            image: const AssetImage('assets/images/satin.webp'),
            alignment: wide ? Alignment.center : Alignment.topCenter,
            colorFilter: ColorFilter.mode(
              context.palette.tone(Colors.transparent, const Color(0x5C180D1A)),
              BlendMode.srcOver,
            ),
            fit: BoxFit.cover,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: wide
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(24, 10, 24, 46),
                  child: Column(
                    children: [
                      Expanded(child: artwork),
                      const SizedBox(height: 2),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 328),
                        child: invitation,
                      ),
                    ],
                  ),
                )
              : Container(
                  constraints: const BoxConstraints(minHeight: 182),
                  padding: const EdgeInsets.fromLTRB(5, 14, 12, 14),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [Color(0x007B1E3A), Color(0xAA36061B)],
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Expanded(flex: 45, child: artwork),
                      Expanded(flex: 55, child: invitation),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
