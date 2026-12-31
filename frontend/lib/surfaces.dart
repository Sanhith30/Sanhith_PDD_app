part of 'design.dart';

/// A brief entrance for a route or tab. The child stays mounted while it moves.
class PanelEntrance extends StatelessWidget {
  const PanelEntrance({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 300),
      tween: Tween<double>(begin: reduceMotion ? 1 : 0, end: 1),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        final progress = reduceMotion ? 1.0 : value;
        return Transform.translate(
          offset: Offset(0, 9 * (1 - progress)),
          child: Opacity(opacity: .55 + progress * .45, child: child),
        );
      },
      child: child,
    );
  }
}

/// A clipped filter keeps glass effects local to the navigation surface.
class GlassPane extends StatelessWidget {
  const GlassPane({
    super.key,
    required this.child,
    this.dark = false,
    this.radius = Sentry.panelRadius,
  });
  final Widget child;
  final bool dark;
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) {
    final highContrast = MediaQuery.highContrastOf(context);
    final palette = context.palette;
    final pane = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: dark
              ? Colors.white24
              : palette.tone(Colors.white, const Color(0xFF514753)),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [
                  const Color(0x20FFFFFF),
                  const Color(0x16FFFFFF),
                  const Color(0x28DBAD88),
                ]
              : [
                  palette.tone(
                    const Color(0xFCFFFFFF),
                    const Color(0xF526222A),
                  ),
                  palette.tone(
                    const Color(0xDDFBF8F8),
                    const Color(0xD4211C26),
                  ),
                  palette.tone(
                    const Color(0xFCFFFFFF),
                    const Color(0xF529222B),
                  ),
                ],
        ),
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
    return ClipRRect(
      borderRadius: radius,
      child: highContrast
          ? ColoredBox(color: dark ? Sentry.wine : palette.surface, child: pane)
          : BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: pane,
            ),
    );
  }
}

class NavigationDock extends StatelessWidget {
  const NavigationDock({
    super.key,
    required this.index,
    required this.onSelect,
    required this.destinations,
    this.compact = false,
  });
  final int index;
  final ValueChanged<int> onSelect;
  final List<NavigationDestination> destinations;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final narrow =
        compact ||
        MediaQuery.sizeOf(context).width < 395 ||
        MediaQuery.textScalerOf(context).scale(1) > 1.1;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(10, 5, 10, 10),
      child: Center(
        heightFactor: 1,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 640),
          decoration: BoxDecoration(
            borderRadius: Sentry.panelRadius,
            gradient: LinearGradient(
              colors: [
                palette.tone(const Color(0xFFEACEC6), const Color(0xFF583447)),
                palette.tone(const Color(0xFFFCF9FC), const Color(0xFF292530)),
                palette.tone(const Color(0xFFE2CFD7), const Color(0xFF45323F)),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: palette.tone(const Color(0x1A471023), Colors.black45),
                blurRadius: 24,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: GlassPane(
            child: Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedAlign(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 270),
                      curve: Curves.easeOutCubic,
                      alignment: AlignmentDirectional(
                        2 * index / (destinations.length - 1) - 1,
                        0,
                      ),
                      child: FractionallySizedBox(
                        widthFactor: 1 / destinations.length,
                        heightFactor: 1,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 6,
                            horizontal: 3,
                          ),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  palette.tone(
                                    const Color(0xFFFFF6F3),
                                    const Color(0xFF553447),
                                  ),
                                  palette.rose,
                                ],
                              ),
                              borderRadius: const BorderRadius.all(
                                Radius.circular(17),
                              ),
                              border: Border.all(
                                color: palette.brand.withValues(alpha: .10),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: palette.action.withValues(alpha: .07),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                NavigationBar(
                  selectedIndex: index,
                  indicatorColor: Colors.transparent,
                  onDestinationSelected: (next) {
                    if (next != index) SentryMotion.select(context);
                    onSelect(next);
                  },
                  labelBehavior: narrow
                      ? NavigationDestinationLabelBehavior.onlyShowSelected
                      : NavigationDestinationLabelBehavior.alwaysShow,
                  animationDuration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  destinations: [
                    for (final (i, item) in destinations.indexed)
                      NavigationDestination(
                        icon: AnimatedScale(
                          duration: SentryMotion.timing(context, 200),
                          scale: i == index ? 1.08 : 1,
                          curve: SentryMotion.curve,
                          child: i == index
                              ? (item.selectedIcon ?? item.icon)
                              : item.icon,
                        ),
                        label: item.label,
                        tooltip: item.tooltip,
                        enabled: item.enabled,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class BrandPanel extends StatelessWidget {
  const BrandPanel({super.key, this.step = 0});
  final int step;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: DecoratedBox(
      decoration: context.palette.cover.copyWith(
        borderRadius: Sentry.panelRadius,
      ),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              EnamelStudy(step: step, size: 318),
              const Text(
                'Saveetha Oral Sentry',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  fontSize: 31,
                  letterSpacing: -.8,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Saveetha Dental College & Hospital',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.4,
                  color: Color(0xFFFFEBED),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class EnamelStudy extends StatelessWidget {
  const EnamelStudy({super.key, this.size, this.step = 0});
  final double? size;
  final int step;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedRotation(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 480),
      curve: Curves.easeOutCubic,
      turns: -.04 * step,
      child: Image.asset(
        'assets/images/enamel_orbit.webp',
        width: size,
        height: size,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
        filterQuality: FilterQuality.medium,
      ),
    ),
  );
}

class SectionLead extends StatelessWidget {
  const SectionLead(this.title, {super.key, required this.icon, this.detail});
  final String title;
  final IconData icon;
  final String? detail;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      DecoratedBox(
        decoration: BoxDecoration(
          color: context.palette.rose,
          borderRadius: Sentry.radius,
        ),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(icon, size: 20, color: context.palette.wine),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: context.palette.section),
            ),
            if (detail != null) ...[
              const SizedBox(height: 4),
              Text(
                detail!,
                style: TextStyle(
                  color: context.palette.secondary,
                  height: 1.35,
                  fontSize: 13,
                ),
              ),
            ],
          ],
        ),
      ),
    ],
  );
}

/// Page titles sit on paper. Illustrations stay clear of patient information.
class WorkspaceTitle extends StatelessWidget {
  const WorkspaceTitle(this.title, {super.key, this.subtitle, this.action});
  final String title;
  final String? subtitle;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: context.palette.header),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                style: TextStyle(
                  height: 1.4,
                  fontSize: 14,
                  color: context.palette.secondary,
                ),
              ),
            ],
          ],
        ),
      ),
      if (action != null) ...[const SizedBox(width: 12), action!],
    ],
  );
}

/// The satin header runs behind Android's status bar in either theme.
class ClinicalHeader extends StatelessWidget {
  const ClinicalHeader({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
    child: DecoratedBox(
      decoration: context.palette.cover.copyWith(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: child,
    ),
  );
}

class WorkflowHeader extends StatelessWidget {
  const WorkflowHeader({
    super.key,
    required this.title,
    required this.detail,
    required this.step,
  });
  final String title;
  final String detail;
  final int step;

  @override
  Widget build(BuildContext context) => ClinicalHeader(
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 12, 16, 18),
        child: Row(
          children: [
            BackButton(
              color: Colors.white,
              onPressed: () => Navigator.pop(context),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.3,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    detail,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.32,
                      color: Color(0xFFFFEBEF),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            GlassPane(
              dark: true,
              radius: Sentry.radius,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                child: Text(
                  'Step $step of 2',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class PhotoPlaceholder extends StatelessWidget {
  const PhotoPlaceholder({
    super.key,
    required this.title,
    required this.detail,
  });
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const ExcludeSemantics(child: CustomPaint(painter: _FocusCorners())),
      Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: context.palette.surface,
                  boxShadow: context.palette.lift,
                ),
                padding: const EdgeInsets.all(16),
                child: Icon(
                  Icons.add_a_photo_outlined,
                  size: 28,
                  color: context.palette.brand,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: context.palette.section,
              ),
              const SizedBox(height: 6),
              Text(
                detail,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: context.palette.secondary,
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

class _FocusCorners extends CustomPainter {
  const _FocusCorners();
  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide < 90) return;
    final paint = Paint()
      ..color = const Color(0xFFB88C98)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2;
    final path = Path()
      ..moveTo(18, 42)
      ..lineTo(18, 28)
      ..quadraticBezierTo(18, 18, 28, 18)
      ..lineTo(42, 18);
    for (final x in [-1.0, 1.0]) {
      for (final y in [-1.0, 1.0]) {
        canvas.save();
        canvas.translate(x < 0 ? size.width : 0, y < 0 ? size.height : 0);
        canvas.scale(x, y);
        canvas.drawPath(path, paint);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_FocusCorners oldDelegate) => false;
}

/// Tracks only the work started by this control. The caller still owns the
/// export, printing, error handling and any audit logging.
class ReportAction extends StatefulWidget {
  const ReportAction({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.iconOnly = false,
    this.foreground,
  });
  final String label;
  final IconData icon;
  final Future<void> Function() onPressed;
  final bool iconOnly;
  final Color? foreground;
  @override
  State<ReportAction> createState() => _ReportActionState();
}

class _ReportActionState extends State<ReportAction> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onPressed();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final color =
        widget.foreground ??
        (widget.iconOnly ? context.palette.wine : Colors.white);
    final icon = _busy
        ? EqualizerBars(
            color: color,
            width: 22,
            semanticsLabel: 'Preparing report',
          )
        : Icon(widget.icon, color: color, size: 21);
    if (widget.iconOnly) {
      return PressSurface(
        child: IconButton(
          tooltip: widget.label,
          onPressed: _busy ? null : _run,
          icon: icon,
        ),
      );
    }
    return PressSurface(
      child: FilledButton.icon(
        onPressed: _busy ? null : _run,
        style: FilledButton.styleFrom(
          disabledBackgroundColor: context.palette.actionDeep,
          disabledForegroundColor: color,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        ),
        icon: icon,
        label: Text(widget.label),
      ),
    );
  }
}

class ReportPhoto extends StatelessWidget {
  const ReportPhoto(this.url, {super.key});
  final String url;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.palette.photoMat,
    child: Image.network(
      url,
      fit: BoxFit.contain,
      semanticLabel: 'Lesion photograph',
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : const Center(
              child: EqualizerBars(
                color: Sentry.champagne,
                semanticsLabel: 'Loading photo',
              ),
            ),
      errorBuilder: (context, error, stack) => const Center(
        child: Text('Photo unavailable', style: TextStyle(color: Colors.white)),
      ),
    ),
  );
}
