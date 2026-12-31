import '../assessment_panels.dart';
import '../design.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../db/local_db.dart';

class WebAiResultScreen extends StatelessWidget {
  const WebAiResultScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final int caseId = ModalRoute.of(context)!.settings.arguments as int;

    return Scaffold(
      backgroundColor: palette.paper,
      appBar: AppBar(
        title: Text(
          'Assessment results',
          style: TextStyle(color: palette.ink, fontWeight: FontWeight.bold),
        ),
        backgroundColor: palette.paper,
        elevation: 0,
        actions: [
          if (MediaQuery.sizeOf(context).width < 560)
            IconButton(
              tooltip: 'Dashboard',
              onPressed: () =>
                  Navigator.pushReplacementNamed(context, '/dashboard'),
              icon: const Icon(Icons.dashboard_outlined),
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: 24),
              child: ElevatedButton.icon(
                onPressed: () =>
                    Navigator.pushReplacementNamed(context, '/dashboard'),
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  size: 16,
                  color: Colors.white,
                ),
                label: const Text(
                  'Dashboard',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: palette.action,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: LocalDb.instance.getCase(caseId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.done &&
              !snapshot.hasData) {
            return Center(
              child: TextButton(
                onPressed: () => Navigator.maybePop(context),
                child: const Text('Assessment unavailable. Go back'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return Center(
              child: EqualizerBars(
                color: palette.brand,
                semanticsLabel: 'Loading assessment',
              ),
            );
          }

          final data = snapshot.data!;
          final String category = data['risk_category'] ?? 'UNKNOWN';
          final String recommendation =
              data['biopsy_recommendation'] ?? 'Consult physician';
          final String confidence = data['confidence'] ?? 'N/A';
          final String imagePath = data['image_path'] ?? '';
          final String patientId = data['patient_id']?.toString() ?? 'Unknown';
          final String patientName = data['patient_name']?.toString() ?? '';

          final double riskScore =
              (data['risk_score'] as num?)?.toDouble() ?? 0.0;
          final double clinicalScore =
              (data['clinical_score'] as num?)?.toDouble() ?? 0.0;
          final double visualScore =
              (data['visual_score'] as num?)?.toDouble() ?? 0.0;

          final List<dynamic> explanations =
              data['risk_explanation_json'] != null
              ? jsonDecode(data['risk_explanation_json'] as String)
              : ['No critical clinical flags identified.'];
          final List<dynamic> suggestions = data['suggestions_json'] != null
              ? jsonDecode(data['suggestions_json'] as String)
              : [];

          Color riskColor, riskBg;
          IconData riskIcon;
          if (category.toLowerCase().contains('high')) {
            riskColor = palette.high;
            riskBg = palette.highSurface;
            riskIcon = Icons.warning_rounded;
          } else if (category.toLowerCase().contains('inter') ||
              category.toLowerCase().contains('med')) {
            riskColor = palette.intermediate;
            riskBg = palette.intermediateSurface;
            riskIcon = Icons.info_rounded;
          } else {
            riskColor = palette.low;
            riskBg = palette.lowSurface;
            riskIcon = Icons.check_circle_rounded;
          }

          return SingleChildScrollView(
            padding: EdgeInsets.all(
              MediaQuery.sizeOf(context).width < 720 ? 14 : 32,
            ),
            child: ClinicalColumns(
              minWidth: 900,
              children: [
                // Left Column: Triage statistics
                Expanded(
                  flex: 10,
                  child: Column(
                    children: [
                      _buildRiskBanner(
                        category,
                        recommendation,
                        confidence,
                        riskColor,
                        riskBg,
                        riskIcon,
                      ),
                      const SizedBox(height: 20),
                      _buildScoreGauges(
                        clinicalScore,
                        visualScore,
                        riskScore,
                        riskColor,
                      ),
                      const SizedBox(height: 20),
                      _buildPatientCard(
                        context,
                        patientId,
                        patientName,
                        imagePath,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 20),
                // Right Column: Factors & Suggestions
                Expanded(
                  flex: 13,
                  child: Column(
                    children: [
                      _buildFactorsCard(context, explanations, riskColor),
                      const SizedBox(height: 20),
                      if (suggestions.isNotEmpty)
                        _buildSuggestionsCard(context, suggestions, riskColor),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildRiskBanner(
    String category,
    String recommendation,
    String confidence,
    Color color,
    Color bg,
    IconData icon,
  ) => AssessmentBanner(
    label: category.toUpperCase(),
    agreement: confidence,
    tint: color,
    background: bg,
    icon: icon,
    recommendation: recommendation.trim().isEmpty
        ? 'No biopsy recommendation recorded.'
        : 'Biopsy: $recommendation',
  );

  Widget _buildScoreGauges(
    double clinical,
    double visual,
    double combined,
    Color color,
  ) => AssessmentScores(
    clinical: clinical,
    visual: visual,
    combined: combined,
    color: color,
  );

  Widget _buildPatientCard(
    BuildContext context,
    String id,
    String name,
    String photo,
  ) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLead(
            'Patient details',
            icon: Icons.person_outline_rounded,
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Icon(Icons.badge_outlined, color: palette.gold, size: 18),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Patient UHID: $id',
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.person_outline, color: palette.gold, size: 18),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Full Name: $name',
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (photo.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                height: 200,
                width: double.infinity,
                color: palette.paper,
                child: ReportPhoto(LocalDb.resolveUrl(photo)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFactorsCard(
    BuildContext context,
    List<dynamic> factors,
    Color color,
  ) {
    final palette = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLead('Risk factors', icon: Icons.fact_check_outlined),
          const SizedBox(height: 8),
          Text(
            factors.isEmpty
                ? 'No risk factors recorded.'
                : 'Findings that contributed to the score.',
            style: TextStyle(color: palette.secondary, fontSize: 13),
          ),
          const SizedBox(height: 20),
          ...factors.map(
            (f) => Padding(
              padding: const EdgeInsets.only(bottom: 12.0),
              child: Row(
                children: [
                  Icon(Icons.error_outline_rounded, color: color, size: 18),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      f.toString(),
                      style: TextStyle(color: palette.ink, fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestionsCard(
    BuildContext context,
    List<dynamic> suggestions,
    Color color,
  ) {
    final palette = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLead(
            'Clinical Differentials',
            icon: Icons.assignment_outlined,
          ),
          const SizedBox(height: 8),
          Text(
            'Review these possibilities with the clinical findings.',
            style: TextStyle(color: palette.secondary, fontSize: 13),
          ),
          const SizedBox(height: 20),
          ...suggestions.map(
            (s) => Padding(
              padding: const EdgeInsets.only(bottom: 12.0),
              child: Row(
                children: [
                  Icon(
                    Icons.bookmark_added_outlined,
                    color: palette.gold,
                    size: 18,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      s.toString(),
                      style: TextStyle(
                        color: palette.ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
