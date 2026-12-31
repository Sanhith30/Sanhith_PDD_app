part of 'design.dart';

abstract final class SentryMotion {
  static const curve = Cubic(.2, .78, .22, 1);

  static Duration timing(BuildContext context, [int ms = 240]) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : Duration(milliseconds: ms);

  static AnimationStyle sheet(BuildContext context) => AnimationStyle(
    duration: timing(context, 260),
    reverseDuration: timing(context, 190),
  );

  static void select(BuildContext context) {
    if (!kIsWeb &&
        Theme.of(context).platform == TargetPlatform.android &&
        !MediaQuery.disableAnimationsOf(context)) {
      HapticFeedback.selectionClick();
    }
  }
}

/// Keep the destination's own state intact as the transition progresses.
/// Only the current page can take input or participate in accessibility.
class WorkspaceSwitcher extends StatefulWidget {
  const WorkspaceSwitcher({
    super.key,
    required this.index,
    required this.child,
  });
  final int index;
  final Widget child;

  @override
  State<WorkspaceSwitcher> createState() => _WorkspaceSwitcherState();
}

class _WorkspaceSwitcherState extends State<WorkspaceSwitcher> {
  double _direction = 1;

  @override
  void didUpdateWidget(WorkspaceSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _direction = widget.index > oldWidget.index ? 1 : -1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final duration = SentryMotion.timing(context, 260);
    final distance = MediaQuery.sizeOf(context).width < 700 ? 18.0 : 26.0;
    final dx =
        _direction *
        (Directionality.of(context) == TextDirection.rtl
            ? -distance
            : distance);
    return ClipRect(
      child: AnimatedSwitcher(
        duration: duration,
        reverseDuration: SentryMotion.timing(context, 155),
        switchInCurve: SentryMotion.curve,
        switchOutCurve: Curves.easeIn,
        layoutBuilder: (current, previous) => Stack(
          fit: StackFit.expand,
          children: [
            for (final page in [
              if (previous.isNotEmpty && duration != Duration.zero)
                previous.last,
              ?current,
            ])
              HeroMode(
                key: page.key,
                enabled: page == current,
                child: ExcludeFocus(
                  excluding: page != current,
                  child: ExcludeSemantics(
                    excluding: page != current,
                    child: IgnorePointer(
                      ignoring: page != current,
                      child: page,
                    ),
                  ),
                ),
              ),
          ],
        ),
        transitionBuilder: (page, animation) {
          final incoming = page.key == ValueKey(widget.index);
          return AnimatedBuilder(
            animation: animation,
            child: page,
            builder: (context, child) {
              final t = duration == Duration.zero ? 1.0 : animation.value;
              return Transform.translate(
                offset: Offset(dx * (incoming ? 1 : -.58) * (1 - t), 0),
                child: Opacity(opacity: t, child: child),
              );
            },
          );
        },
        child: KeyedSubtree(key: ValueKey(widget.index), child: widget.child),
      ),
    );
  }
}

/// Only screen geometry travels with the case id. Deep links and notifications
/// can still open the same route using a plain integer.
class CaseOpening {
  const CaseOpening._(this.id, this.rect, this.viewport);
  final int id;
  final Rect rect;
  final Size viewport;

  static Object fromRow(BuildContext context, int id) {
    if (MediaQuery.disableAnimationsOf(context)) return id;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return id;
    final size = MediaQuery.sizeOf(context);
    final rect = (box.localToGlobal(Offset.zero) & box.size).intersect(
      Offset.zero & size,
    );
    if (rect.isEmpty || !rect.isFinite) return id;
    return CaseOpening._(id, rect, size);
  }

  static int idOf(BuildContext context) {
    final value = ModalRoute.of(context)!.settings.arguments;
    return value is CaseOpening ? value.id : value as int;
  }
}

class SentryPageTransitions extends PageTransitionsBuilder {
  const SentryPageTransitions();
  @override
  Duration get transitionDuration => const Duration(milliseconds: 300);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 220);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final args = route.settings.arguments;
    final fromRow =
        args is CaseOpening && args.viewport == MediaQuery.sizeOf(context);
    final direction = Directionality.of(context) == TextDirection.rtl
        ? -1.0
        : 1.0;
    final sideways = const {
      '/profile',
      '/settings',
      '/history',
      '/analytics',
      '/case_detail',
      '/change_password',
      '/forgot_password',
      '/image_upload',
    }.contains(route.settings.name);
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = reduced ? 1.0 : SentryMotion.curve.transform(animation.value);
        final offset = sideways
            ? Offset(direction * 26, 0)
            : const Offset(0, 12);
        return ClipRRect(
          clipper: fromRow && !reduced && t < 1
              ? _CaseClip(args.rect, t)
              : null,
          clipBehavior: fromRow && !reduced && t < 1
              ? Clip.antiAlias
              : Clip.none,
          child: Transform.translate(
            offset: (fromRow ? const Offset(0, 9) : offset) * (1 - t),
            child: Opacity(
              opacity: fromRow ? (t * 2).clamp(0, 1).toDouble() : t,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

class _CaseClip extends CustomClipper<RRect> {
  const _CaseClip(this.source, this.progress);
  final Rect source;
  final double progress;
  @override
  RRect getClip(Size size) => RRect.fromRectAndRadius(
    Rect.lerp(source, Offset.zero & size, progress)!,
    Radius.circular(20 * (1 - progress)),
  );
  @override
  bool shouldReclip(_CaseClip old) =>
      old.progress != progress || old.source != source;
}

/// Preserve Material's focus traversal, barrier, return value and back handling.
Future<T?> showClinicalDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final duration = SentryMotion.timing(context, 190);
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    animationStyle: AnimationStyle(duration: duration, curve: Curves.easeOut),
    builder: (context) {
      final animation = ModalRoute.of(context)?.animation;
      if (animation == null || duration == Duration.zero) {
        return builder(context);
      }
      return ScaleTransition(
        scale: animation
            .drive(CurveTween(curve: SentryMotion.curve))
            .drive(Tween(begin: .972, end: 1.0)),
        child: builder(context),
      );
    },
  );
}

/// Adds depth without consuming gestures owned by buttons and scroll views.
class PressSurface extends StatefulWidget {
  const PressSurface({
    super.key,
    required this.child,
    this.scale = .985,
    this.lift = 2,
  });
  final Widget child;
  final double scale;
  final double lift;
  @override
  State<PressSurface> createState() => _PressSurfaceState();
}

class _PressSurfaceState extends State<PressSurface> {
  bool _hover = false;
  Offset? _origin;
  void _release() {
    if (_origin != null) setState(() => _origin = null);
  }

  @override
  Widget build(BuildContext context) {
    final down = _origin != null;
    final duration = SentryMotion.timing(context, down ? 95 : 180);
    final move = duration != Duration.zero;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Listener(
        onPointerDown: (event) => setState(() => _origin = event.position),
        onPointerUp: (_) => _release(),
        onPointerCancel: (_) => _release(),
        onPointerMove: (event) {
          if (_origin != null && (_origin! - event.position).distance > 9) {
            _release();
          }
        },
        child: AnimatedContainer(
          duration: duration,
          curve: SentryMotion.curve,
          transformAlignment: Alignment.center,
          transform: Matrix4.identity()
            ..translateByDouble(
              0,
              move && _hover && !down ? -widget.lift : 0,
              0,
              1,
            )
            ..scaleByDouble(
              move && down ? widget.scale : 1,
              move && down ? widget.scale : 1,
              1,
              1,
            ),
          child: widget.child,
        ),
      ),
    );
  }
}
