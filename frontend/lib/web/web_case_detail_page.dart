import '../assessment_panels.dart';
import '../design.dart';
import '../case_report.dart';
import '../db/session.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../db/local_db.dart';

class WebCaseDetailPage extends StatelessWidget {
  const WebCaseDetailPage({super.key});


  Future<void> _exportPdfReport(Map<String, dynamic> c, {bool download = false}) async {
    final doc = await createCaseReport();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Padding(
            padding: const pw.EdgeInsets.all(32),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                reportHeading('Clinical assessment report'),
                pw.SizedBox(height: 20),
                pw.Text('Patient Name: ${c['patient_name'] ?? 'N/A'}'),
                pw.Text('Patient UHID: ${c['patient_id'] ?? 'N/A'}'),
                pw.Text('Assessing Clinician: ${c['doctor_name'] ?? 'N/A'}'),
                pw.Text('Screened Date: ${DateTime.fromMillisecondsSinceEpoch(c['created_at'] as int? ?? 0).toLocal()}'),
                pw.SizedBox(height: 20),
                pw.Text('Clinical findings', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 15, color: const PdfColor.fromInt(0xFF641832))),
                pw.SizedBox(height: 8),
                pw.Text('Risk Level: ${(c['risk_category'] ?? 'PENDING').toString().toUpperCase()}'),
                pw.Text('Risk Severity Index: ${double.tryParse(c['risk_score']?.toString() ?? '0')?.toStringAsFixed(1)}%'),
                pw.Text('Biopsy Indication: ${c['biopsy_recommendation'] ?? 'N/A'}'),
              ],
            ),
          );
        },
      ),
    );

    final bytes = await doc.save();
    final name = 'Clinical_Report_${c['id']}.pdf';
    if (download) {
      await Printing.sharePdf(bytes: bytes, filename: name);
    } else {
      await Printing.layoutPdf(name: name, onLayout: (_) async => bytes);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final int caseId = CaseOpening.idOf(context);

    return Scaffold(
      backgroundColor: palette.paper,
      appBar: AppBar(
        title: Text('Clinical Assessment Report', style: TextStyle(color: palette.ink, fontWeight: FontWeight.bold)),
        backgroundColor: palette.paper,
        elevation: 0,
        iconTheme: IconThemeData(color: palette.ink),
      ),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: LocalDb.instance.getCase(caseId),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.done && !snap.hasData) {
            return Center(child: TextButton(
              onPressed: () => Navigator.maybePop(context),
              child: const Text('Case unavailable. Go back'),
            ));
          }
          if (!snap.hasData) {
            return Center(child: EqualizerBars(color: palette.brand, semanticsLabel: 'Loading case details'));
          }
          final c = snap.data!;
          if (c['status'] == 'Pending Image Analysis' || c['risk_category'] == 'ERROR') {
            final own = c['doctor_id']?.toString() == Session.instance.doctorId;
            return Center(child: TextButton(
              onPressed: () {
                if (own) {
                  Navigator.pushReplacementNamed(context, '/image_upload', arguments: caseId);
                } else {
                  Navigator.maybePop(context);
                }
              },
              child: Text(own ? 'Resume image analysis' : 'Analysis pending. Go back'),
            ));
          }

          final String patId   = c['patient_id']?.toString()   ?? 'Unknown';
          final String patName = c['patient_name']?.toString() ?? '';
          final String doctorName = c['doctor_name']?.toString() ?? 'Unknown';
          final String risk    = c['risk_category']?.toString() ?? 'PENDING';
          final String imagePath = c['image_path']?.toString()  ?? '';
          final double riskScore = (c['risk_score'] as num?)?.toDouble() ?? 0.0;
          final double clinicalScore = (c['clinical_score'] as num?)?.toDouble() ?? 0.0;
          final double visualScore = (c['visual_score'] as num?)?.toDouble() ?? 0.0;
          final String biopsy  = c['biopsy_recommendation']?.toString() ?? '';
          final String conf    = c['confidence']?.toString() ?? '';

          final int ms = (c['created_at'] as int?) ?? 0;
          final DateTime dt = DateTime.fromMillisecondsSinceEpoch(ms);
          final String dateStr = '${dt.day.toString().padLeft(2,'0')}/${dt.month.toString().padLeft(2,'0')}/${dt.year}  ${dt.hour.toString().padLeft(2,'0')}:${dt.minute.toString().padLeft(2,'0')}';

          final List<dynamic> explanations = c['risk_explanation_json'] != null
              ? jsonDecode(c['risk_explanation_json'] as String) : [];
          final List<dynamic> suggestions  = c['suggestions_json'] != null
              ? jsonDecode(c['suggestions_json'] as String) : [];

          Map<String, dynamic> clinical = {};
          try {
            clinical = c['clinical_json'] != null && c['clinical_json'].toString().isNotEmpty
                ? Map<String, dynamic>.from(jsonDecode(c['clinical_json'] as String))
                : {};
          } catch (_) {}

          final Map<String, dynamic> demo    = Map<String, dynamic>.from(clinical['demographics']       ?? {});
          final Map<String, dynamic> lesion  = Map<String, dynamic>.from(clinical['lesionHistory']      ?? {});
          final Map<String, dynamic> exam    = Map<String, dynamic>.from(clinical['clinicalExam']       ?? {});
          final Map<String, dynamic> assoc   = Map<String, dynamic>.from(clinical['associatedFindings'] ?? {});

          Color riskColor, riskBg;
          IconData riskIcon;
          if (risk.toUpperCase().contains('HIGH')) {
            riskColor = palette.high;
            riskBg = palette.highSurface;
            riskIcon = Icons.warning_rounded;
          } else if (risk.toUpperCase().contains('INTERMEDIATE') || risk.toUpperCase().contains('MODERATE')) {
            riskColor = palette.intermediate;
            riskBg = palette.intermediateSurface;
            riskIcon = Icons.info_rounded;
          } else {
            riskColor = palette.low;
            riskBg = palette.lowSurface;
            riskIcon = Icons.check_circle_rounded;
          }

          return SingleChildScrollView(
            padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 720 ? 14 : 32),
            child: ClinicalColumns(
              minWidth: 900,
              children: [
                // Left Column: Core case description
                Expanded(
                  flex: 10,
                  child: Column(
                    children: [
                      // Header panel with export actions
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: palette.panel,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              runSpacing: 8,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Case Reference: #$caseId', style: TextStyle(color: palette.ink, fontSize: 18, fontWeight: FontWeight.bold)),
                                    const SizedBox(height: 4),
                                    Text('Screened on $dateStr', style: TextStyle(color: palette.secondary, fontSize: 13)),
                                  ],
                                ),
                                ReportAction(
                                  label: 'Download PDF', iconOnly: true,
                                  icon: Icons.download_rounded,
                                  onPressed: () => _exportPdfReport(c, download: true),
                                ),
                                ReportAction(
                                  label: 'Print PDF', icon: Icons.print_outlined,
                                  onPressed: () => _exportPdfReport(c),
                                ),
                              ],
                            ),
                            Divider(height: 32, color: palette.line),
                            _buildInfoText(context, 'Patient Name', patName),
                            const SizedBox(height: 10),
                            _buildInfoText(context, 'Patient UHID', patId),
                            const SizedBox(height: 10),
                            _buildInfoText(context, 'Assessing Clinician', doctorName),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      // Risk classification card
                      _buildRiskBanner(risk, biopsy, conf, riskColor, riskBg, riskIcon),
                      const SizedBox(height: 20),
                      _buildScoreGauges(clinicalScore, visualScore, riskScore, riskColor),
                      const SizedBox(height: 20),
                      if (imagePath.isNotEmpty) _buildImageCard(context, imagePath),
                    ],
                  ),
                ),
                const SizedBox(width: 20),
                // Right Column: Complete checklist parameters & explanations
                Expanded(
                  flex: 13,
                  child: Column(
                    children: [
                      _buildClinicalDetailsCard(context, demo, lesion, exam, assoc),
                      const SizedBox(height: 20),
                      _buildFactorsCard(context, explanations, riskColor),
                      const SizedBox(height: 20),
                      if (suggestions.isNotEmpty) _buildSuggestionsCard(context, suggestions, riskColor),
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

  Widget _buildRiskBanner(String category, String recommendation, String confidence,
      Color color, Color bg, IconData icon) => AssessmentBanner(
    label: category, agreement: confidence, tint: color, background: bg, icon: icon,
    recommendation: recommendation.trim().isEmpty
        ? 'No biopsy recommendation recorded.' : 'Biopsy: $recommendation',
  );

  Widget _buildScoreGauges(double clinical, double visual, double combined, Color color) =>
      AssessmentScores(clinical: clinical, visual: visual, combined: combined, color: color);

  Widget _buildImageCard(BuildContext context, String photo) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: context.palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLead('Lesion Image Record', icon: Icons.photo_outlined),
          const SizedBox(height: 20),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              height: 220,
              width: double.infinity,
              color: context.palette.paper,
              child: ReportPhoto(LocalDb.resolveUrl(photo)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildClinicalDetailsCard(BuildContext context, Map<String, dynamic> demo, Map<String, dynamic> lesion, Map<String, dynamic> exam, Map<String, dynamic> assoc) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLead('Clinical Parameters & Findings', icon: Icons.fact_check_outlined),
          const SizedBox(height: 20),
          _buildParamSection(context, 'A. Demographics & Habits', [
            'Smoking status: ${demo['smokingStatus'] ?? "No"} (${demo['smokingDuration'] ?? 0} yrs)',
            'Smokeless tobacco: ${demo['smokelessTobacco'] == true ? "Yes" : "No"}',
            'Alcohol: ${demo['alcohol'] ?? "No"}',
            'Diabetes: ${demo['diabetes'] == true ? "Yes" : "No"}',
            'Immunocompromised: ${demo['immunocompromised'] == true ? "Yes" : "No"}',
          ]),
          Divider(height: 28, color: palette.line),
          _buildParamSection(context, 'B. Lesion History', [
            'Duration: ${lesion['duration'] ?? "N/A"}',
            'Onset: ${lesion['onset'] ?? "N/A"}',
            'Recurrence: ${lesion['recurrence'] ?? "N/A"}',
            'Pain profile: ${lesion['pain'] ?? "N/A"}',
            'Healing pattern: ${lesion['healingPattern'] ?? "N/A"}',
          ]),
          Divider(height: 28, color: palette.line),
          _buildParamSection(context, 'C. Clinical Examination', [
            'Anatomical site: ${exam['site'] ?? "N/A"}',
            'Size: ${exam['size'] ?? 0} mm',
            'Shape: ${exam['shape'] ?? "N/A"}',
            'Margins: ${exam['margins'] ?? "N/A"}',
            'Edge description: ${exam['edge'] ?? "N/A"}',
            'Induration: ${exam['induration'] == true ? "Yes" : "No"}',
            'Bleeding on palpation: ${exam['bleeding'] == true ? "Yes" : "No"}',
          ]),
        ],
      ),
    );
  }

  Widget _buildParamSection(BuildContext context, String title, List<String> details) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: TextStyle(color: palette.ink, fontSize: 14, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 20,
          runSpacing: 10,
          children: details.map((d) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(color: palette.paper, borderRadius: BorderRadius.circular(8), border: Border.all(color: palette.line)),
                child: Text(d, style: TextStyle(color: palette.ink, fontSize: 13)),
              )).toList(),
        ),
      ],
    );
  }

  Widget _buildFactorsCard(BuildContext context, List<dynamic> factors, Color color) {
    final palette = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Risk factors', style: TextStyle(color: palette.ink, fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),
          if (factors.isEmpty)
            Text('No risk factors recorded.', style: TextStyle(color: palette.secondary, fontSize: 13))
          else
            ...factors.map((f) => Padding(
                  padding: const EdgeInsets.only(bottom: 12.0),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline_rounded, color: color, size: 18),
                      const SizedBox(width: 12),
                      Expanded(child: Text(f.toString(), style: TextStyle(color: palette.ink, fontSize: 14.5))),
                    ],
                  ),
                )),
        ],
      ),
    );
  }

  Widget _buildSuggestionsCard(BuildContext context, List<dynamic> suggestions, Color color) {
    final palette = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Differentials suggestions', style: TextStyle(color: palette.ink, fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),
          ...suggestions.map((s) => Padding(
                padding: const EdgeInsets.only(bottom: 12.0),
                child: Row(
                  children: [
                    Icon(Icons.bookmark_added_outlined, color: palette.gold, size: 18),
                    const SizedBox(width: 12),
                    Expanded(child: Text(s.toString(), style: TextStyle(color: palette.ink, fontSize: 14.5, fontWeight: FontWeight.w500))),
                  ],
                ),
              )),
        ],
      ),
    );
  }

  Widget _buildInfoText(BuildContext context, String label, String value) {
    return Row(
      children: [
        Text('$label: ', style: TextStyle(color: context.palette.secondary, fontSize: 14, fontWeight: FontWeight.w500)),
        Text(value, style: TextStyle(color: context.palette.ink, fontSize: 14, fontWeight: FontWeight.bold)),
      ],
    );
  }
}
