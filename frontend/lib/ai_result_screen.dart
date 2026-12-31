import 'assessment_panels.dart';
import 'design.dart';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'db/local_db.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  AI RESULT SCREEN  ·  "Surgical Luxury"
//  Reads from PostgreSQL backend API
// ─────────────────────────────────────────────────────────────────────────────

class AiResultScreen extends StatelessWidget {
  const AiResultScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final int caseId =
        ModalRoute.of(context)!.settings.arguments as int;

    return Scaffold(
      backgroundColor: palette.paper,
      body: FutureBuilder<Map<String, dynamic>?>(
        future: LocalDb.instance.getCase(caseId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.done && !snapshot.hasData) {
            return Center(child: TextButton(
              onPressed: () => Navigator.maybePop(context),
              child: const Text('Assessment unavailable. Go back'),
            ));
          }
          if (!snapshot.hasData) {
            return Center(child: EqualizerBars(color: palette.brand, semanticsLabel: 'Loading assessment'));
          }

          final data = snapshot.data!;

          final String category   = data['risk_category']         ?? 'UNKNOWN';
          final String recommendation = data['biopsy_recommendation'] ?? 'Consult physician';
          final String confidence = data['confidence']             ?? 'N/A';
          final String imagePath  = data['image_path']             ?? '';
          final String patientId  = data['patient_id']?.toString() ?? 'Unknown';
          final String patientName = data['patient_name']?.toString() ?? '';

          final double riskScore  = (data['risk_score'] as num?)?.toDouble() ?? 0.0;
          final double clinicalScore = (data['clinical_score'] as num?)?.toDouble() ?? 0.0;
          final double visualScore = (data['visual_score'] as num?)?.toDouble() ?? 0.0;

          final List<dynamic> explanations =
              data['risk_explanation_json'] != null
                  ? jsonDecode(data['risk_explanation_json'] as String)
                  : ['No critical clinical flags identified.'];
          final List<dynamic> suggestions =
              data['suggestions_json'] != null
                  ? jsonDecode(data['suggestions_json'] as String)
                  : [];

          // Derive colours
          Color riskColor, riskBg;
          IconData riskIcon;
          String riskLabel;

          if (category.toLowerCase().contains('high')) {
            riskColor = palette.high;
            riskBg    = palette.highSurface;
            riskIcon  = Icons.warning_rounded;
            riskLabel = 'HIGH RISK';
          } else if (category.toLowerCase().contains('inter') || category.toLowerCase().contains('med')) {
            riskColor = palette.intermediate;
            riskBg    = palette.intermediateSurface;
            riskIcon  = Icons.info_rounded;
            riskLabel = 'INTERMEDIATE';
          } else if (category.toLowerCase().contains('low')) {
            riskColor = palette.low;
            riskBg    = palette.lowSurface;
            riskIcon  = Icons.check_circle_rounded;
            riskLabel = 'LOW RISK';
          } else {
            riskColor = palette.secondary;
            riskBg    = palette.field;
            riskIcon  = Icons.hourglass_empty_rounded;
            riskLabel = category.toUpperCase();
          }

          return Column(children: [
            _buildHeader(context, riskColor),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  _buildRiskBanner(
                    riskLabel: riskLabel, recommendation: recommendation,
                    confidence: confidence, riskColor: riskColor,
                    riskBg: riskBg, riskIcon: riskIcon,
                  ),
                  const SizedBox(height: 20),
                  _buildScoreGauges(clinicalScore, visualScore, riskScore, riskColor),
                  const SizedBox(height: 20),
                  _buildPatientStrip(context, patientId, patientName),
                  const SizedBox(height: 20),
                  _buildImageCard(context, imagePath),
                  const SizedBox(height: 20),
                  _buildFactorsCard(context, explanations, riskColor),
                  const SizedBox(height: 20),
                  if (suggestions.isNotEmpty)
                    _buildSuggestionsCard(context, suggestions, riskColor),
                ]),
              ),
            ),
            _buildReturnButton(context),
          ]);
        },
      ),
    );
  }

  Widget _buildHeader(BuildContext context, Color riskColor) {
    return ClinicalHeader(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 20),
          child: Row(children: [
            IconButton(
              onPressed: () => Navigator.pushReplacementNamed(context, '/dashboard'),
              icon: const Icon(Icons.arrow_back_ios_new_rounded,
                  color: Colors.white, size: 18),
            ),
            const SizedBox(width: 4),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              const Text('Assessment results', style: TextStyle(
                  color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
              Text('Clinical Decision Support', style: TextStyle(
                  color: Colors.white.withAlpha(222), fontSize: 12)),
            ])),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withAlpha((255 * 0.12).round()),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: context.palette.gold.withAlpha((255 * 0.4).round()), width: 1),
              ),
              child: Text('Completed', style: TextStyle(
                  color: Sentry.champagne, fontSize: 12,
                  fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _buildRiskBanner({
    required String riskLabel, required String recommendation,
    required String confidence, required Color riskColor,
    required Color riskBg, required IconData riskIcon,
  }) => AssessmentBanner(
    label: riskLabel, agreement: confidence, tint: riskColor,
    recommendation: recommendation.trim().isEmpty
        ? 'No biopsy recommendation recorded.' : 'Biopsy: $recommendation',
    background: riskBg, icon: riskIcon,
  );

  Widget _buildScoreGauges(double clinical, double visual, double combined, Color riskColor) =>
      AssessmentScores(clinical: clinical, visual: visual, combined: combined,
        color: riskColor, clinicalLabel: 'Clinical', visualLabel: 'Image AI', combinedLabel: 'Combined');

  Widget _buildPatientStrip(BuildContext context, String patientId, String patientName) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: palette.panel,
      child: Row(children: [
        Container(width: 36, height: 36,
            decoration: BoxDecoration(color: palette.brand.withAlpha((255 * 0.08).round()),
                borderRadius: BorderRadius.circular(10)),
            child: Icon(Icons.person_rounded,
                color: palette.brand.withAlpha((255 * 0.7).round()), size: 18)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Text(patientId, style: TextStyle(color: palette.ink, fontSize: 13.5,
              fontWeight: FontWeight.w700)),
          if (patientName.isNotEmpty)
            Text(patientName, style: TextStyle(color: palette.secondary, fontSize: 12)),
        ])),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(color: palette.gold.withAlpha((255 * 0.10).round()),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: palette.gold.withAlpha((255 * 0.30).round()), width: 1)),
          child: Text('Assessed', style: TextStyle(
              color: palette.gold.withAlpha((255 * 0.85).round()), fontSize: 12,
              fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }

  Widget _buildImageCard(BuildContext context, String imagePath) {
    final palette = context.palette;
    Widget imageWidget;
    
    if (imagePath.isEmpty) {
      imageWidget = Center(child: Column(
        mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.image_not_supported_outlined,
               size: 40, color: palette.secondary),
          const SizedBox(height: 8),
          Text('No image captured',
               style: TextStyle(color: palette.secondary,
                   fontSize: 12)),
        ]));
    } else if (imagePath.startsWith('/static') || imagePath.startsWith('http')) {
      final String fullUrl = imagePath.startsWith('http')
          ? imagePath
          : '${LocalDb.baseUrl}$imagePath';
      imageWidget = Image.network(
        fullUrl,
        headers: const {'Bypass-Tunnel-Reminder': 'true'},
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.broken_image_outlined, size: 40, color: palette.secondary),
              const SizedBox(height: 8),
              Text('Failed to load image', style: TextStyle(color: palette.secondary, fontSize: 12)),
            ],
          ),
        ),
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Center(
            child: EqualizerBars(color: palette.brand, semanticsLabel: 'Loading photo'),
          );
        },
      );
    } else if (!kIsWeb && File(imagePath).existsSync()) {
      imageWidget = Image.file(File(imagePath), fit: BoxFit.contain);
    } else {
      imageWidget = Center(child: Column(
        mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.image_not_supported_outlined,
               size: 40, color: palette.secondary),
          const SizedBox(height: 8),
          Text('Image file not found',
               style: TextStyle(color: palette.secondary,
                   fontSize: 12)),
        ]));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Lesion Image', style: TextStyle(color: palette.ink, fontSize: 14,
          fontWeight: FontWeight.w600)),
      const SizedBox(height: 10),
      Container(
        height: 220, width: double.infinity,
        decoration: BoxDecoration(
          color: palette.tone(const Color(0xFFF3EDE8), palette.field),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: palette.line),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: imageWidget,
        ),
      ),
    ]);
  }

  Widget _buildFactorsCard(BuildContext context, List<dynamic> explanations, Color riskColor) {
    final palette = context.palette;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Key Contributing Factors', style: TextStyle(color: palette.ink,
          fontSize: 14, fontWeight: FontWeight.w600)),
      const SizedBox(height: 10),
      Container(
        decoration: palette.panel,
        child: Column(
          children: explanations.asMap().entries.map((e) {
            final isLast = e.key == explanations.length - 1;
            return Column(children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 12),
                child: Row(children: [
                  Container(width: 28, height: 28,
                      decoration: BoxDecoration(
                          color: riskColor.withAlpha((255 * 0.10).round()),
                          borderRadius: BorderRadius.circular(8)),
                      child: Icon(Icons.warning_amber_rounded,
                          color: riskColor, size: 15)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(e.value.toString(),
                      style: TextStyle(color: palette.ink, fontSize: 13,
                          fontWeight: FontWeight.w500))),
                ]),
              ),
              if (!isLast) Divider(height: 0, color: palette.line),
            ]);
          }).toList(),
        ),
      ),
    ]);
  }

  Widget _buildSuggestionsCard(BuildContext context, List<dynamic> suggestions, Color riskColor) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Differential Diagnoses', style: TextStyle(color: context.palette.ink,
          fontSize: 14, fontWeight: FontWeight.w600)),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: context.palette.panel,
        child: Wrap(
          spacing: 8, runSpacing: 8,
          children: suggestions.map((s) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: riskColor.withAlpha((255 * 0.07).round()),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: riskColor.withAlpha((255 * 0.18).round()), width: 1),
            ),
            child: Text(s.toString(), style: TextStyle(
                color: riskColor.withAlpha((255 * 0.85).round()), fontSize: 12,
                fontWeight: FontWeight.w600)),
          )).toList(),
        ),
      ),
    ]);
  }

  Widget _buildReturnButton(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 30),
      decoration: BoxDecoration(color: palette.surface,
          border: Border(top: BorderSide(color: palette.line, width: 1))),
      child: SizedBox(
        width: double.infinity, height: 52,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => Navigator.pushReplacementNamed(context, '/dashboard'),
            borderRadius: BorderRadius.circular(14),
            child: Ink(
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [palette.action, palette.actionDeep],
                    begin: Alignment.topLeft, end: Alignment.bottomRight),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [BoxShadow(color: palette.brand.withAlpha((255 * 0.35).round()),
                    blurRadius: 16, offset: const Offset(0, 6))],
              ),
              child: const Center(child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.dashboard_rounded, color: Colors.white, size: 18),
                  SizedBox(width: 10),
                  Text('Return to Dashboard', style: TextStyle(
                      color: Colors.white, fontSize: 15,
                      fontWeight: FontWeight.w600)),
                ],
              )),
            ),
          ),
        ),
      ),
    );
  }
}
