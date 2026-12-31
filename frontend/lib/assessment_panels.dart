import 'package:flutter/material.dart';
import 'design.dart';

/// The calling screen supplies the recorded category, recommendation and
/// agreement. Presentation must never infer a category from a percentage.
class AssessmentBanner extends StatelessWidget {
  const AssessmentBanner({
    super.key,
    required this.label,
    required this.recommendation,
    required this.agreement,
    required this.tint,
    required this.background,
    required this.icon,
    this.score,
  });
  final String label;
  final String recommendation;
  final String agreement;
  final Color tint;
  final Color background;
  final IconData icon;
  final double? score;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: context.palette.panel.copyWith(
      border: Border.all(color: tint.withValues(alpha: .22)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              decoration: BoxDecoration(
                color: background,
                borderRadius: Sentry.radius,
              ),
              padding: const EdgeInsets.all(11),
              child: Icon(icon, color: tint, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Risk category',
                    style: TextStyle(
                      color: context.palette.secondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Semantics(
                    header: true,
                    child: Text(
                      label,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: tint,
                        fontSize: 20,
                        letterSpacing: -.4,
                        height: 1.16,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (score != null) ...[
          const SizedBox(height: 15),
          _Reading(
            label: 'Combined risk',
            value: score!,
            decimalPlaces: 0,
            color: tint,
          ),
        ],
        const Divider(height: 30),
        Text(
          recommendation,
          style: TextStyle(
            color: context.palette.ink,
            fontWeight: FontWeight.w600,
            fontSize: 15,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Clinical agreement: $agreement',
          style: TextStyle(
            fontSize: 14,
            color: context.palette.secondary,
            height: 1.4,
          ),
        ),
      ],
    ),
  );
}

class AssessmentScores extends StatelessWidget {
  const AssessmentScores({
    super.key,
    required this.clinical,
    required this.visual,
    required this.combined,
    required this.color,
    this.clinicalLabel = 'Clinical AI',
    this.visualLabel = 'Visual AI',
    this.combinedLabel = 'Combined Risk',
  });

  final double clinical, visual, combined;
  final Color color;
  final String clinicalLabel, visualLabel, combinedLabel;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: context.palette.panel,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Assessment scores', style: context.palette.section),
        const SizedBox(height: 20),
        _Reading(
          label: clinicalLabel,
          value: clinical,
          color: context.palette.wine,
        ),
        const SizedBox(height: 18),
        _Reading(
          label: visualLabel,
          value: visual,
          color: context.palette.visualScore,
        ),
        const Divider(height: 32),
        _Reading(
          label: combinedLabel,
          value: combined,
          color: color,
          primary: true,
        ),
      ],
    ),
  );
}

/// A fixed scale makes small differences between scores easier to compare.
class _Reading extends StatelessWidget {
  const _Reading({
    required this.label,
    required this.value,
    required this.color,
    this.decimalPlaces = 1,
    this.primary = false,
  });
  final String label;
  final double value;
  final Color color;
  final int decimalPlaces;
  final bool primary;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  color: context.palette.ink,
                  fontWeight: primary ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${value.toStringAsFixed(decimalPlaces)}%',
              style: TextStyle(
                fontSize: primary ? 21 : 16,
                fontWeight: FontWeight.w700,
                color: primary ? color : context.palette.ink,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: LinearProgressIndicator(
            value: (value / 100).clamp(0.0, 1.0),
            color: color,
            minHeight: primary ? 9 : 6,
            backgroundColor: color.withValues(alpha: .1),
            borderRadius: Sentry.radius,
          ),
        ),
      ],
    ),
  );
}
