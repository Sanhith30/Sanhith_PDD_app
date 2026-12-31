import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'design.dart';

String clinicianGreeting(String displayName) {
  final hour = DateTime.now().hour;
  final period = hour < 12
      ? 'morning'
      : hour < 17
      ? 'afternoon'
      : 'evening';
  final name = displayName.trim();
  return name.isEmpty || name == 'Clinician'
      ? 'Good $period'
      : 'Good $period, $name';
}

/// Risk is taken from each patient's most recent case, never from the score.
enum PatientFilter {
  all('All'),
  high('High'),
  intermediate('Intermediate'),
  low('Low');

  const PatientFilter(this.label);
  final String label;
  Color tint(BuildContext context) => switch (this) {
    PatientFilter.all => context.palette.brand,
    PatientFilter.high => context.palette.high,
    PatientFilter.intermediate => context.palette.intermediate,
    PatientFilter.low => context.palette.low,
  };

  static PatientFilter? category(Object? value) {
    final text = value.toString().toLowerCase();
    if (text.contains('high')) return high;
    if (text.contains('intermediate') || text.contains('moderate')) {
      return intermediate;
    }
    if (text.contains('low')) return low;
    return null;
  }

  bool includes(Map<String, dynamic> patient) =>
      this == all || category(patient['risk_category']) == this;
}

class PatientOverview {
  PatientOverview(List<Map<String, dynamic>> cases)
    : totalCases = cases.length {
    final seen = <String>{};
    for (final item in cases) {
      if (!seen.add(item['patient_id']?.toString() ?? 'unknown')) continue;
      patients.add(item);
      final category = PatientFilter.category(item['risk_category']);
      if (category != null) counts[category] = (counts[category] ?? 0) + 1;
    }
    counts[PatientFilter.all] = patients.length;
  }
  final int totalCases;
  final patients = <Map<String, dynamic>>[];
  final counts = <PatientFilter, int>{};
}

class DashboardPanels extends StatelessWidget {
  const DashboardPanels({
    super.key,
    required this.overview,
    required this.selected,
    required this.onFilter,
    required this.onNewCase,
  });
  final PatientOverview? overview;
  final PatientFilter selected;
  final ValueChanged<PatientFilter> onFilter;
  final VoidCallback onNewCase;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final wide = box.maxWidth >= 736 && scale <= 1.25;
      final hero = _ScreeningCard(
        onNewCase: () {
          SentryMotion.select(context);
          onNewCase();
        },
      );
      final summary = _SummaryPanel(
        overview: overview,
        selected: selected,
        onFilter: (filter) {
          if (selected != filter) SentryMotion.select(context);
          onFilter(filter);
        },
      );
      if (wide) {
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 10, child: hero),
              const SizedBox(width: 22),
              Expanded(flex: 11, child: summary),
            ],
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [hero, const SizedBox(height: 16), summary],
      );
    },
  );
}

const _panelRadius = Sentry.panelRadius;

class _ScreeningCard extends StatelessWidget {
  const _ScreeningCard({required this.onNewCase});
  final VoidCallback onNewCase;
  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: _panelRadius,
        boxShadow: [
          BoxShadow(
            color: Color(0x28771B38),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: _panelRadius,
        child: DecoratedBox(
          decoration: context.palette.cover,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              const Positioned.fill(child: _DentalStage()),
              FractionallySizedBox(
                widthFactor: .56,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 26, 4, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Oral lesion\nscreening',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            height: 1.12,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -.75,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      PressSurface(
                        child: FilledButton.icon(
                          onPressed: onNewCase,
                          icon: const Icon(Icons.add_rounded, size: 20),
                          label: const Text(
                            'New case',
                            textAlign: TextAlign.center,
                          ),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(132, 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            foregroundColor: const Color(0xFF59102A),
                            backgroundColor: Sentry.champagne,
                            textStyle: const TextStyle(
                              fontFamily: 'Roboto',
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                            shape: const RoundedRectangleBorder(
                              borderRadius: Sentry.radius,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The light responds only to a deliberate press. The existing turntable
/// render stays at its natural proportions. Touch drags still scroll the page.
class _DentalStage extends StatefulWidget {
  const _DentalStage();
  @override
  State<_DentalStage> createState() => _DentalStageState();
}

class _DentalStageState extends State<_DentalStage> {
  Offset _target = Offset.zero;
  void _aim(Offset point) {
    final size = context.size;
    if (size == null || size.isEmpty) return;
    setState(
      () => _target = Offset(
        (point.dx / size.width - .5) * 2,
        (point.dy / size.height - .5) * 2,
      ),
    );
  }

  void _reset() {
    if (_target != Offset.zero) setState(() => _target = Offset.zero);
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: still ? null : (event) => _aim(event.localPosition),
      onPointerUp: (_) => _reset(),
      onPointerCancel: (_) => _reset(),
      child: TweenAnimationBuilder<Offset>(
        tween: Tween(begin: Offset.zero, end: still ? Offset.zero : _target),
        curve: SentryMotion.curve,
        duration: SentryMotion.timing(context, 280),
        builder: (_, position, child) =>
            CustomPaint(painter: _StagePainter(position), child: child),
        child: Align(
          alignment: const Alignment(.93, -.05),
          child: FractionallySizedBox(
            widthFactor: .46,
            heightFactor: .94,
            child: RepaintBoundary(
              child: Image.asset(
                still
                    ? 'assets/images/molar.webp'
                    : 'assets/images/molar_turn.webp',
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
                excludeFromSemantics: true,
                gaplessPlayback: true,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The same gold concentric detail as the launch screen, projected below the molar.
class _StagePainter extends CustomPainter {
  const _StagePainter(this.lightPosition);
  final Offset lightPosition;
  @override
  void paint(Canvas canvas, Size size) {
    final anchor = Offset(size.width * .75, size.height * .485);
    final d = math.min(size.width * .46, size.height * .94);
    final light = Rect.fromCircle(
      center: anchor + lightPosition * (d * .18),
      radius: d * .91,
    );
    canvas.drawOval(
      light,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xD9EB7E72), Color(0x55DD645D), Color(0x00E18482)],
          stops: [0, .54, 1],
        ).createShader(light),
    );
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    for (final (radius, alpha) in [
      (.51, 78),
      (.63, 42),
      (.78, 28),
      (.96, 20),
    ]) {
      canvas.drawCircle(
        anchor,
        d * radius,
        pen..color = const Color(0xFFF0C286).withAlpha(alpha),
      );
    }
    final base = Offset(anchor.dx, anchor.dy + d * .415);
    final shadow = Rect.fromCenter(
      center: base,
      width: d * .82,
      height: d * .157,
    );
    canvas.drawOval(
      shadow,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xB0240315), Color(0x00240315)],
        ).createShader(shadow),
    );
    canvas.drawOval(
      Rect.fromCenter(center: base, width: d * .68, height: d * .082),
      pen..color = const Color(0xA7F1BB7F),
    );
    canvas.drawOval(
      Rect.fromCenter(center: base, width: d * .92, height: d * .136),
      pen..color = const Color(0x5CE7B77B),
    );
    canvas.save();
    canvas.translate(anchor.dx, anchor.dy);
    canvas.rotate(lightPosition.dx * .29 + lightPosition.dy * .21);
    canvas.translate(-anchor.dx, -anchor.dy);
    final ring = Rect.fromCircle(center: anchor, radius: d * .51);
    canvas.drawArc(
      ring,
      math.pi * 1.04,
      .87,
      false,
      pen
        ..strokeWidth = 1.5
        ..color = const Color(0xFFEED09C),
    );
    canvas.drawArc(ring, .18, .48, false, pen..color = const Color(0xFFC89061));
    canvas.drawCircle(
      anchor + Offset.fromDirection(math.pi * 1.04 + .87, d * .51),
      2.1,
      Paint()..color = const Color(0xFFFFE7BA),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StagePainter oldDelegate) =>
      lightPosition != oldDelegate.lightPosition;
}

class _SummaryPanel extends StatelessWidget {
  const _SummaryPanel({
    required this.overview,
    required this.selected,
    required this.onFilter,
  });
  final PatientOverview? overview;
  final PatientFilter selected;
  final ValueChanged<PatientFilter> onFilter;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final counts = overview?.counts ?? const <PatientFilter, int>{};
    final total = overview?.patients.length ?? 0;
    const risks = [
      PatientFilter.high,
      PatientFilter.intermediate,
      PatientFilter.low,
    ];
    final unclassified =
        total - risks.fold<int>(0, (n, item) => n + (counts[item] ?? 0));
    final small =
        MediaQuery.sizeOf(context).width < 365 ||
        MediaQuery.textScalerOf(context).scale(1) > 1.2;
    void toggle(PatientFilter risk) =>
        onFilter(selected == risk ? PatientFilter.all : risk);
    return DecoratedBox(
      decoration: palette.panel,
      child: Padding(
        padding: EdgeInsets.fromLTRB(small ? 10 : 16, 18, small ? 10 : 16, 15),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: small ? 2 : 6),
              child: Row(
                children: [
                  _RiskRing(
                    totals: [
                      for (final risk in risks) counts[risk] ?? 0,
                      unclassified,
                    ],
                    selected: selected,
                    size: small ? 54 : 74,
                    toggle: toggle,
                  ),
                  SizedBox(width: small ? 10 : 20),
                  _total(context, 'Patients', overview?.patients.length),
                  Container(width: 1, height: 40, color: palette.line),
                  SizedBox(width: small ? 10 : 22),
                  _total(context, 'Cases', overview?.totalCases),
                ],
              ),
            ),
            const SizedBox(height: 17),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final risk in risks)
                  Expanded(
                    flex: risk == PatientFilter.intermediate ? 13 : 10,
                    child: _RiskTile(
                      risk: risk,
                      count: overview == null ? null : counts[risk] ?? 0,
                      selected: selected == risk,
                      onTap: () => toggle(risk),
                    ),
                  ),
              ],
            ),
            if (unclassified > 0)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  '$unclassified without a risk category',
                  style: TextStyle(fontSize: 12, color: palette.secondary),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _total(BuildContext context, String name, int? count) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            name,
            style: TextStyle(
              color: context.palette.secondary,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: _Count(value: count, color: context.palette.ink, size: 30),
        ),
      ],
    ),
  );
}

/// Animate only the change between recorded totals. No invented intermediate
/// patient counts or risk values are displayed.
class _Count extends StatelessWidget {
  const _Count({required this.value, required this.color, required this.size});
  final int? value;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: SentryMotion.timing(context, 240),
    switchInCurve: SentryMotion.curve,
    layoutBuilder: (current, previous) => Stack(
      alignment: Alignment.centerLeft,
      children: [
        for (final widget in previous) ExcludeSemantics(child: widget),
        ?current,
      ],
    ),
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: animation.drive(
          Tween(begin: const Offset(0, .16), end: Offset.zero),
        ),
        child: child,
      ),
    ),
    child: Text(
      value?.toString() ?? '…',
      key: ValueKey(value),
      style: TextStyle(
        color: color,
        fontSize: size,
        height: 1.12,
        letterSpacing: -.6,
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
  );
}

class _RiskTile extends StatelessWidget {
  const _RiskTile({
    required this.risk,
    required this.count,
    required this.selected,
    required this.onTap,
  });
  final PatientFilter risk;
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = risk.tint(context);
    final label = '${risk.label} risk';
    return Semantics(
      button: true,
      enabled: count != null,
      selected: selected,
      label: count == null
          ? 'Loading ${risk.label.toLowerCase()} risk count'
          : '$label, $count ${count == 1 ? 'patient' : 'patients'}',
      hint: selected ? 'Show all patients' : 'Filter by risk',
      child: Tooltip(
        excludeFromSemantics: true,
        message: selected
            ? 'Show all patients'
            : 'Show ${risk.label.toLowerCase()} risk patients',
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: PressSurface(
            child: Material(
              animationDuration: SentryMotion.timing(context, 190),
              color: color.withValues(
                alpha: selected
                    ? .14
                    : context.palette.isDark
                    ? .085
                    : .055,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: Sentry.radius,
                side: BorderSide(
                  color: color.withValues(alpha: selected ? .8 : .09),
                ),
              ),
              child: InkWell(
                borderRadius: Sentry.radius,
                onTap: count == null ? null : onTap,
                hoverColor: color.withValues(alpha: .065),
                child: ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 11,
                      horizontal: 5,
                    ),
                    child: Column(
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (selected)
                                Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: Icon(
                                    Icons.check_circle_rounded,
                                    color: color,
                                    size: 15,
                                  ),
                                ),
                              _Count(value: count, color: color, size: 21),
                            ],
                          ),
                        ),
                        const SizedBox(height: 5),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              color: selected ? color : context.palette.ink,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RiskRing extends StatelessWidget {
  const _RiskRing({
    required this.totals,
    required this.selected,
    required this.size,
    required this.toggle,
  });
  final List<int> totals;
  final PatientFilter selected;
  final double size;
  final ValueChanged<PatientFilter> toggle;
  static const _segments = [
    PatientFilter.high,
    PatientFilter.intermediate,
    PatientFilter.low,
    PatientFilter.all,
  ];

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final count = totals.fold<int>(0, (sum, value) => sum + value);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final colors = [
      palette.high,
      palette.intermediate,
      palette.low,
      palette.subtle,
    ];
    final active = selected == PatientFilter.all
        ? -1
        : _segments.indexOf(selected);
    return ExcludeSemantics(
      child: MouseRegion(
        cursor: count == 0 ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: count == 0
              ? null
              : (event) {
                  final delta =
                      event.localPosition - Offset(size / 2, size / 2);
                  if (delta.distance > size / 2) return;
                  if (delta.distance < size * .31) {
                    toggle(PatientFilter.all);
                    return;
                  }
                  final fraction =
                      (delta.direction + math.pi / 2) %
                      (2 * math.pi) /
                      (2 * math.pi);
                  int end = 0;
                  for (var i = 0; i < totals.length; i++) {
                    end += totals[i];
                    if (fraction * count < end) {
                      toggle(_segments[i]);
                      return;
                    }
                  }
                },
          child: RepaintBoundary(
            child: SizedBox.square(
              dimension: size,
              child: TweenAnimationBuilder<double>(
                duration: SentryMotion.timing(context, 340),
                tween: Tween<double>(
                  begin: reduced ? 1 : 0,
                  end: count > 0 ? 1 : 0,
                ),
                curve: SentryMotion.curve,
                builder: (_, t, child) => CustomPaint(
                  painter: _RiskPainter(
                    totals,
                    colors,
                    palette.line,
                    active,
                    t,
                  ),
                  child: child,
                ),
                child: Center(
                  child: Icon(
                    active < 0
                        ? Icons.people_outline_rounded
                        : Icons.close_rounded,
                    size: size * .34,
                    color: active < 0 ? palette.secondary : colors[active],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RiskPainter extends CustomPainter {
  const _RiskPainter(
    this.values,
    this.colors,
    this.track,
    this.active,
    this.progress,
  );
  final List<int> values;
  final List<Color> colors;
  final Color track;
  final int active;
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<int>(0, (sum, n) => sum + n);
    final radius = size.shortestSide * .42;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: radius,
    );
    final width = size.shortestSide * .105;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = track;
    if (total == 0 || progress < 1) canvas.drawOval(rect, pen);
    if (total == 0) return;
    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      if (values[i] == 0) continue;
      final sweep = math.pi * 2 * values[i] / total;
      final gap = values[i] == total ? 0.0 : math.min(.076, sweep * .15);
      pen.color = active < 0 || active == i
          ? colors[i]
          : colors[i].withValues(alpha: .24);
      pen.strokeWidth = active == i ? width * 1.33 : width;
      canvas.drawArc(
        rect,
        start + gap / 2,
        (sweep - gap) * progress,
        false,
        pen,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_RiskPainter old) =>
      old.progress != progress ||
      old.active != active ||
      old.track != track ||
      !listEquals(old.values, values) ||
      !listEquals(old.colors, colors);
}

class RiskLabel extends StatelessWidget {
  const RiskLabel(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) {
    final color =
        PatientFilter.category(label)?.tint(context) ??
        context.palette.secondary;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 9),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(shape: BoxShape.circle, color: color),
              child: const SizedBox.square(dimension: 6),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DashboardListHeading extends StatelessWidget {
  const DashboardListHeading({
    super.key,
    required this.title,
    required this.filter,
    required this.clear,
    this.action,
  });
  final String title;
  final PatientFilter filter;
  final VoidCallback clear;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -.45,
                  color: context.palette.ink,
                ),
              ),
            ),
          ),
          ?action,
        ],
      ),
      AnimatedSize(
        alignment: AlignmentDirectional.topStart,
        duration: SentryMotion.timing(context, 185),
        curve: SentryMotion.curve,
        child: filter == PatientFilter.all
            ? const SizedBox.shrink()
            : InputChip(
                label: Text('${filter.label} risk'),
                onDeleted: () {
                  SentryMotion.select(context);
                  clear();
                },
                deleteButtonTooltipMessage: 'Show all patients',
                backgroundColor: filter.tint(context).withValues(alpha: .08),
                labelStyle: TextStyle(color: filter.tint(context)),
                deleteIconColor: filter.tint(context),
              ),
      ),
    ],
  );
}

class DashboardEmpty extends StatelessWidget {
  const DashboardEmpty({super.key, required this.filtered, this.clear});
  final bool filtered;
  final VoidCallback? clear;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
    child: Center(
      child: Column(
        children: [
          Icon(
            filtered ? Icons.search_off_rounded : Icons.folder_open_outlined,
            size: 32,
            color: context.palette.secondary,
          ),
          const SizedBox(height: 10),
          Text(
            filtered ? 'No matching patients' : 'No assessments yet',
            style: TextStyle(
              color: context.palette.ink,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (filtered)
            TextButton(onPressed: clear, child: const Text('Clear filters'))
          else
            Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Choose New case to record an assessment.',
                style: TextStyle(color: context.palette.secondary),
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    ),
  );
}

class DashboardInitials extends StatelessWidget {
  const DashboardInitials(this.name, {super.key});
  final String name;

  String get _initials {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where(
          (word) =>
              word.isNotEmpty &&
              !RegExp(r'^dr\.?$', caseSensitive: false).hasMatch(word),
        )
        .toList();
    if (words.isEmpty) return '?';
    return (words.first.characters.first +
            (words.length > 1 ? words.last.characters.first : ''))
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.palette.tone(const Color(0xFFF4E3DC), context.palette.rose),
    child: Center(
      child: Text(
        _initials,
        style: TextStyle(
          color: context.palette.brand,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

class DashboardRetry extends StatelessWidget {
  const DashboardRetry({super.key, required this.retry});
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(
            'Patient records could not be loaded.',
            textAlign: TextAlign.center,
            style: context.palette.section,
          ),
          const SizedBox(height: 6),
          const Text(
            'Check your connection and try again. If your session has expired, sign in again.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: retry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ],
      ),
    ),
  );
}
