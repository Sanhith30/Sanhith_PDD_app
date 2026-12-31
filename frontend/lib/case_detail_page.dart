import 'assessment_panels.dart';
import 'design.dart';
import 'case_report.dart';
import 'db/session.dart';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/foundation.dart'; // Added for kIsWeb
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'db/local_db.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  CASE DETAIL PAGE  ·  Screen 14
//  Full clinical breakdown of a single assessed case
//  Reads from PostgreSQL backend API
// ─────────────────────────────────────────────────────────────────────────────

class CaseDetailPage extends StatelessWidget {
  const CaseDetailPage({super.key});

  @override
  Widget build(BuildContext context) {
    final int caseId =
        CaseOpening.idOf(context);

    return Scaffold(
      backgroundColor: context.palette.paper,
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
            return Center(child: EqualizerBars(color: context.palette.brand, semanticsLabel: 'Loading case details'));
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
          return _buildBody(context, c);
        },
      ),
    );
  }

  Widget _buildBody(BuildContext context, Map<String, dynamic> c) {
    final palette = context.palette;
    final String patId   = c['patient_id']?.toString()   ?? 'Unknown';
    final String patName = c['patient_name']?.toString() ?? '';
    final String doctorName = c['doctor_name']?.toString() ?? 'Unknown';
    final String risk    = c['risk_category']?.toString() ?? 'PENDING';
    final String status  = c['status']?.toString()        ?? '';
    final String imagePath = c['image_path']?.toString()  ?? '';
    final double riskScore = (c['risk_score'] as num?)?.toDouble() ?? 0.0;
    final String biopsy  = c['biopsy_recommendation']?.toString() ?? '';
    final String conf    = c['confidence']?.toString() ?? '';

    final int ms = (c['created_at'] as int?) ?? 0;
    final DateTime dt = DateTime.fromMillisecondsSinceEpoch(ms);
    final String dateStr =
        '${dt.day.toString().padLeft(2,'0')}/'
        '${dt.month.toString().padLeft(2,'0')}/${dt.year}  '
        '${dt.hour.toString().padLeft(2,'0')}:${dt.minute.toString().padLeft(2,'0')}';

    final List<dynamic> explanations = c['risk_explanation_json'] != null
        ? jsonDecode(c['risk_explanation_json'] as String) : [];
    final List<dynamic> suggestions  = c['suggestions_json'] != null
        ? jsonDecode(c['suggestions_json'] as String) : [];

    Map<String, dynamic> clinical = {};
    try {
      clinical = c['clinical_json'] != null &&
              c['clinical_json'].toString().isNotEmpty
          ? Map<String, dynamic>.from(
              jsonDecode(c['clinical_json'] as String))
          : {};
    } catch (_) {}

    final Map<String, dynamic> demo    = Map<String, dynamic>.from(clinical['demographics']       ?? {});
    final Map<String, dynamic> lesion  = Map<String, dynamic>.from(clinical['lesionHistory']      ?? {});
    final Map<String, dynamic> exam    = Map<String, dynamic>.from(clinical['clinicalExam']       ?? {});
    final Map<String, dynamic> assoc   = Map<String, dynamic>.from(clinical['associatedFindings'] ?? {});

    // Risk colours
    Color riskColor, riskBg;
    IconData riskIcon;
    if (risk.toUpperCase().contains('HIGH')) {
      riskColor = palette.high;
      riskBg    = palette.highSurface;
      riskIcon  = Icons.warning_rounded;
    } else if (risk.toUpperCase().contains('INTERMEDIATE')) {
      riskColor = palette.intermediate;
      riskBg    = palette.intermediateSurface;
      riskIcon  = Icons.info_rounded;
    } else if (risk.toUpperCase().contains('LOW')) {
      riskColor = palette.low;
      riskBg    = palette.lowSurface;
      riskIcon  = Icons.check_circle_rounded;
    } else {
      riskColor = palette.secondary;
      riskBg    = palette.field;
      riskIcon  = Icons.hourglass_empty_rounded;
    }

    final patPhoto = c['patient_photo']?.toString() ?? '';

    return Column(children: [
      _header(context, patId, doctorName, risk, riskColor, c),
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            // ── Patient & Date strip ──────────────────────────────────────
            _patientStrip(context, patId, patName, dateStr, status, patPhoto),
            const SizedBox(height: 16),

            // ── Risk banner ───────────────────────────────────────────────
            _riskBanner(risk, riskScore, biopsy, conf,
                riskColor, riskBg, riskIcon),
            const SizedBox(height: 20),

            // ── Patient Trend (Clinical Progression) ──────────────────────
            _sectionTitle(context, 'Clinical Risk Progression'),
            const SizedBox(height: 12),
            _trendCard(context, patId),
            const SizedBox(height: 20),

            // ── Lesion Image ──────────────────────────────────────────────
            _imageCard(context, imagePath),
            const SizedBox(height: 20),

            // ── Key Factors ───────────────────────────────────────────────
            if (explanations.isNotEmpty) ...[
              _sectionTitle(context, 'Key Risk Factors'),
              const SizedBox(height: 10),
              _factorsCard(context, explanations, riskColor),
              const SizedBox(height: 20),
            ],

            // ── Differential diagnoses ─────────────────────────────────
            if (suggestions.isNotEmpty) ...[
              _sectionTitle(context, 'Differential Diagnoses'),
              const SizedBox(height: 10),
              _suggestionsCard(context, suggestions, riskColor),
              const SizedBox(height: 20),
            ],

            // ── Section A · Demographics ──────────────────────────────────
            _sectionTitle(context, 'A · Patient Demographics'),
            const SizedBox(height: 10),
            _clinicalCard(context, [
              _row(context, 'Smoking Status',     demo['smokingStatus']    ?? 'N/A'),
              if ((demo['smokingStatus'] ?? '') != 'No') ...[
                _row(context, 'Smoking Duration', '${demo['smokingDuration'] ?? 'N/A'} yrs'),
                _row(context, 'Frequency',        demo['smokingFrequency'] ?? 'N/A'),
              ],
              _row(context, 'Smokeless Tobacco',  _bool(demo['smokelessTobacco'])),
              _row(context, 'Alcohol Use',        demo['alcohol']          ?? 'N/A'),
              _row(context, 'Diabetes',           _bool(demo['diabetes'])),
              _row(context, 'Immunocompromised',  _bool(demo['immunocompromised'])),
              _row(context, 'Autoimmune',         _bool(demo['autoimmune'])),
              _row(context, 'Steroids',           _bool(demo['steroids'])),
              _row(context, 'Chemotherapy',       _bool(demo['chemotherapy'])),
              _row(context, 'Immunosuppressants', _bool(demo['immunosuppressants'])),
            ]),
            const SizedBox(height: 16),

            // ── Section B · Lesion History ────────────────────────────────
            _sectionTitle(context, 'B · Lesion History'),
            const SizedBox(height: 10),
            _clinicalCard(context, [
              _row(context, 'Duration',         lesion['duration']       ?? 'N/A'),
              _row(context, 'Onset',            lesion['onset']          ?? 'N/A'),
              _row(context, 'Recurrence',       lesion['recurrence']     ?? 'N/A'),
              _row(context, 'Pain',             lesion['pain']           ?? 'N/A'),
              _row(context, 'Healing Pattern',  lesion['healingPattern'] ?? 'N/A'),
            ]),
            const SizedBox(height: 16),

            // ── Section C · Clinical Exam ─────────────────────────────────
            _sectionTitle(context, 'C · Clinical Examination'),
            const SizedBox(height: 10),
            _clinicalCard(context, [
              _row(context, 'Anatomical Site',  exam['site']?.toString().replaceAll('⚠️','').trim() ?? 'N/A'),
              _row(context, 'Lesion Size',      '${exam['size'] ?? 0} mm'),
              _row(context, 'Shape',            exam['shape']    ?? 'N/A'),
              _row(context, 'Margins',          exam['margins']  ?? 'N/A'),
              _row(context, 'Edge Type',        exam['edge']?.toString().replaceAll('(Risk ⚠️)','').trim() ?? 'N/A'),
              _row(context, 'Induration',       _bool(exam['induration'])),
              _row(context, 'Bleeding on Touch',_bool(exam['bleeding'])),
            ]),
            const SizedBox(height: 16),

            // ── Section D · Associated Findings ──────────────────────────
            _sectionTitle(context, 'D · Associated Findings'),
            const SizedBox(height: 10),
            _clinicalCard(context, [
              _row(context, 'Lymph Node Palpable', _bool(assoc['lymphPalpable'])),
              if (assoc['lymphPalpable'] == true) ...[
                _row(context, 'Node Tender',    assoc['tender']       ?? 'N/A'),
                _row(context, 'Node Mobility',  assoc['nodeMobility'] ?? 'N/A'),
              ],
              _row(context, 'Paraesthesia',     _bool(assoc['paraesthesia'])),
              _row(context, 'Weight Loss',      _bool(assoc['weightLoss'])),
              _row(context, 'Fever',            _bool(assoc['fever'])),
            ]),
          ]),
        ),
      ),
    ]);
  }

  // ── Header ────────────────────────────────────────────────────────────────
  Widget _header(BuildContext context, String patId, String doctorName,
      String risk, Color riskColor, Map<String, dynamic> selectedCase) {
    return ClinicalHeader(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 20),
          child: Row(children: [
            IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back_ios_new_rounded,
                  color: Colors.white, size: 18),
            ),
            const SizedBox(width: 4),
            Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Case detail · $patId',
                  style: const TextStyle(color: Colors.white, fontSize: 16,
                      fontWeight: FontWeight.w600)),
              Text('Assessed by Dr. $doctorName',
                  style: TextStyle(color: Colors.white.withAlpha((255 * 0.85).round()),
                      fontSize: 12, fontWeight: FontWeight.w500)),
            ])),
            if (MediaQuery.sizeOf(context).width >= 500) ...[
              Flexible(child: Text(risk, textAlign: TextAlign.end,
                style: const TextStyle(color: Sentry.champagne, fontSize: 13, fontWeight: FontWeight.w700))),
              const SizedBox(width: 8),
            ],
            if (!kIsWeb && Platform.isAndroid)
              ReportAction(
                label: 'Download PDF', iconOnly: true, foreground: Colors.white,
                icon: Icons.download_rounded,
                onPressed: () => _generatePdfReport(context, selectedCase, download: true),
              ),
            ReportAction(
              label: 'Generate Clinical Report', iconOnly: true, foreground: Colors.white,
              icon: Icons.share_rounded,
              onPressed: () => _generatePdfReport(context, selectedCase),
            ),
          ]),
        ),
      ),
    );
  }

  // ── Patient strip ─────────────────────────────────────────────────────────
  Widget _patientStrip(BuildContext context, String id, String name, String date, String status, String photo) {
    final palette = context.palette;
    Widget photoWidget;
    if (photo.isEmpty) {
      photoWidget = Icon(Icons.person_rounded, color: palette.brand.withAlpha((255 * 0.7).round()), size: 20);
    } else if (photo.startsWith('/static') || photo.startsWith('http')) {
      final String fullUrl = photo.startsWith('http')
          ? photo
          : '${LocalDb.baseUrl}$photo';
      photoWidget = Image.network(
        fullUrl,
        headers: const {'Bypass-Tunnel-Reminder': 'true'},
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) =>
            Icon(Icons.person_rounded, color: palette.brand.withAlpha((255 * 0.7).round()), size: 20),
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Center(
            child: SizedBox(
              width: 14, height: 14,
              child: EqualizerBars(color: palette.brand, semanticsLabel: 'Loading photo'),
            ),
          );
        },
      );
    } else if (!kIsWeb && File(photo).existsSync()) {
      photoWidget = Image.file(File(photo), fit: BoxFit.cover);
    } else {
      photoWidget = Icon(Icons.person_rounded, color: palette.brand.withAlpha((255 * 0.7).round()), size: 20);
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: palette.panel,
      child: Row(children: [
        Container(width: 42, height: 42,
            decoration: BoxDecoration(color: palette.brand.withAlpha((255 * 0.08).round()),
                borderRadius: BorderRadius.circular(12)),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: photoWidget,
            )),
        const SizedBox(width: 12),
        Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(id, style: TextStyle(color: palette.ink, fontSize: 14,
              fontWeight: FontWeight.w700)),
          if (name.isNotEmpty)
            Text(name, style: TextStyle(color: palette.secondary, fontSize: 12)),
          Text(date, style: TextStyle(color: palette.secondary,
              fontSize: 12)),
        ])),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: status == 'Completed'
                ? palette.lowSurface : palette.intermediateSurface,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(status,
              style: TextStyle(
                color: status == 'Completed'
                    ? palette.low : palette.intermediate,
                fontSize: 12, fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }

  // ── Risk banner ───────────────────────────────────────────────────────────
  Widget _riskBanner(String risk, double score, String biopsy, String conf,
      Color riskColor, Color riskBg, IconData riskIcon) => AssessmentBanner(
    label: risk, score: score, recommendation: biopsy, agreement: conf,
    tint: riskColor, background: riskBg, icon: riskIcon,
  );

  Widget _imageCard(BuildContext context, String imagePath) {
    final palette = context.palette;
    Widget imageWidget;
    
    if (imagePath.isEmpty) {
      imageWidget = Center(child: Column(
        mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.image_not_supported_outlined,
               size: 36, color: palette.secondary),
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
              Icon(Icons.broken_image_outlined, size: 36, color: palette.secondary),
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
               size: 36, color: palette.secondary),
          const SizedBox(height: 8),
          Text('Image file not found',
               style: TextStyle(color: palette.secondary,
                   fontSize: 12)),
        ]));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _sectionTitle(context, 'Lesion Image'),
      const SizedBox(height: 10),
      Container(
        height: 200, width: double.infinity,
        decoration: BoxDecoration(
          color: palette.tone(const Color(0xFFF3EDE8), palette.field),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: palette.line),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: imageWidget,
        ),
      ),
    ]);
  }

  // ── Section title ─────────────────────────────────────────────────────────
  Widget _sectionTitle(BuildContext context, String t) => Row(children: [
    Container(width: 4, height: 16,
        decoration: BoxDecoration(color: context.palette.brand,
            borderRadius: BorderRadius.circular(2))),
    const SizedBox(width: 8),
    Text(t, style: TextStyle(color: context.palette.ink, fontSize: 13.5,
        fontWeight: FontWeight.w700)),
  ]);

  // ── Clinical card ─────────────────────────────────────────────────────────
  Widget _clinicalCard(BuildContext context, List<Widget> rows) => Container(
    decoration: context.palette.panel,
    child: Column(
      children: rows.asMap().entries.map((e) {
        final isLast = e.key == rows.length - 1;
        return Column(children: [
          e.value,
          if (!isLast) Divider(height: 0, color: context.palette.line, indent: 16, endIndent: 16),
        ]);
      }).toList(),
    ),
  );

  Widget _row(BuildContext context, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
    child: Row(children: [
      Expanded(flex: 2, child: Text(label,
          style: TextStyle(color: context.palette.secondary, fontSize: 12.5,
              fontWeight: FontWeight.w500))),
      Expanded(flex: 3, child: Text(value,
          style: TextStyle(color: context.palette.ink, fontSize: 12.5,
              fontWeight: FontWeight.w600),
          textAlign: TextAlign.right)),
    ]),
  );

  // ── Factors card ──────────────────────────────────────────────────────────
  Widget _factorsCard(BuildContext context, List<dynamic> items, Color riskColor) => Container(
    decoration: context.palette.panel,
    child: Column(
      children: items.asMap().entries.map((e) {
        final isLast = e.key == items.length - 1;
        return Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            child: Row(children: [
              Container(width: 26, height: 26,
                  decoration: BoxDecoration(
                      color: riskColor.withAlpha((255 * 0.10).round()),
                      borderRadius: BorderRadius.circular(7)),
                  child: Icon(Icons.warning_amber_rounded,
                      color: riskColor, size: 14)),
              const SizedBox(width: 10),
              Expanded(child: Text(e.value.toString(),
                  style: TextStyle(color: context.palette.ink, fontSize: 12.5,
                      fontWeight: FontWeight.w500))),
            ]),
          ),
          if (!isLast) Divider(height: 0, color: context.palette.line),
        ]);
      }).toList(),
    ),
  );

  // ── Suggestions card ──────────────────────────────────────────────────────
  Widget _suggestionsCard(BuildContext context, List<dynamic> items, Color riskColor) => Container(
    padding: const EdgeInsets.all(14),
    decoration: context.palette.panel,
    child: Wrap(
      spacing: 8, runSpacing: 8,
      children: items.map((s) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: riskColor.withAlpha((255 * 0.07).round()),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: riskColor.withAlpha((255 * 0.18).round()), width: 1),
        ),
        child: Text(s.toString(), style: TextStyle(color: riskColor,
            fontSize: 12, fontWeight: FontWeight.w600)),
      )).toList(),
    ),
  );

  // ── Trend Card ────────────────────────────────────────────────────────────
  Widget _trendCard(BuildContext context, String patientId) {
    final palette = context.palette;
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: LocalDb.instance.getPatientHistory(patientId),
      builder: (context, snap) {
        if (!snap.hasData || snap.data!.isEmpty) {
          return const SizedBox.shrink();
        }
        final history = snap.data!;
        if (history.length < 2) {
          return Container(
            width: double.infinity, padding: const EdgeInsets.all(16),
            decoration: palette.panel,
            child: Text('A trend appears after the second assessment.',
                textAlign: TextAlign.center, style: TextStyle(color: palette.secondary, fontSize: 12)),
          );
        }

        final List<FlSpot> spots = [];
        for (int i = 0; i < history.length; i++) {
          final score = (history[i]['risk_score'] as num?)?.toDouble() ?? 0.0;
          spots.add(FlSpot(i.toDouble(), score));
        }

        return Container(
          height: 200, width: double.infinity,
          padding: const EdgeInsets.fromLTRB(10, 20, 24, 10),
          decoration: palette.panel,
          child: LineChart(
            LineChartData(
              gridData: const FlGridData(show: false),
              titlesData: const FlTitlesData(
                rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(showTitles: true, reservedSize: 30, interval: 25),
                ),
              ),
              borderData: FlBorderData(show: false),
              lineBarsData: [
                LineChartBarData(
                  spots: spots,
                  isCurved: true,
                  color: palette.brand,
                  barWidth: 3,
                  dotData: const FlDotData(show: true),
                  belowBarData: BarAreaData(
                    show: true,
                    color: palette.brand.withAlpha((255 * 0.1).round()),
                  ),
                ),
              ],
              minY: 0, maxY: 100,
            ),
          ),
        );
      },
    );
  }

  // ── PDF Generation ────────────────────────────────────────────────────────
  Future<void> _generatePdfReport(BuildContext context, Map<String, dynamic> c,
      {bool download = false}) async {
    try {
      final downloaded = await _exportReport(c, download);
      if (downloaded && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PDF saved to Downloads')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not export PDF. Please try again.')),
        );
      }
    }
  }

  Future<bool> _exportReport(Map<String, dynamic> c, bool download) async {
    final patientId = c['patient_id']?.toString() ?? 'Unknown';
    final timestamp = c['created_at'] as int?;
    final assessmentDate = timestamp == null
        ? 'N/A'
        : DateTime.fromMillisecondsSinceEpoch(timestamp).toString().split('.')[0];
    final doc = await createCaseReport();

    // Parse clinical JSON for tables
    Map<String, dynamic> clinical = {};
    try { clinical = jsonDecode(c['clinical_json'] ?? '{}'); } catch(_) {}
    final demo   = clinical['demographics']       ?? {};
    final lesion = clinical['lesionHistory']      ?? {};
    final exam   = clinical['clinicalExam']       ?? {};
    final assoc  = clinical['associatedFindings'] ?? {};
    final factors = jsonDecode(c['risk_explanation_json'] ?? '[]');

    // Risk Color
    final risk = (c['risk_category'] ?? '').toString().toUpperCase();
    final pdfColor = risk.contains('HIGH') ? PdfColors.red900 : (risk.contains('INTER') ? PdfColors.orange900 : PdfColors.green900);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        header: (pw.Context context) => pw.Column(children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('SAVEETHA DENTAL COLLEGE & HOSPITAL', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 16, color: PdfColor.fromInt(0xFF7B1E3A))),
                  pw.Text('Saveetha Institute of Medical & Technical Sciences', style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                  pw.Text('Department of Oral Medicine and Radiology', style: pw.TextStyle(fontSize: 10, color: PdfColors.grey900)),
                ],
              ),
              pw.Container(
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400)),
                child: pw.Text('CLINICAL REPORT', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Divider(color: PdfColor.fromInt(0xFF641832), thickness: 1.5),
          pw.SizedBox(height: 20),
        ]),
        footer: (pw.Context context) => pw.Column(children: [
          pw.Divider(color: PdfColors.grey300),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('Saveetha Oral Sentry  /  Clinical report', style: pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
              pw.Text('Page ${context.pageNumber} of ${context.pagesCount}', style: pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
            ],
          ),
        ]),
        build: (pw.Context context) {
          return [
            // 1. Patient & Case Info
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  _pdfLabelValue('Patient Name', c['patient_name'] ?? 'N/A'),
                  _pdfLabelValue('Patient ID',   patientId),
                  _pdfLabelValue('Assessed By',  'Dr. ${c['doctor_name'] ?? 'Unknown'}'),
                ])),
                pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  _pdfLabelValue('Assessment Date', assessmentDate),
                  _pdfLabelValue('Report ID', 'SOR-${c['id']}'),
                  _pdfLabelValue('Status', c['status'] ?? 'Completed'),
                ])),
              ],
            ),

            pw.SizedBox(height: 25),

            // 2. Risk Summary Box
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                border: pw.Border.all(color: pdfColor, width: 2),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    pw.Text('AI RISK CLASSIFICATION', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: pdfColor)),
                    pw.Text(risk, style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: pdfColor)),
                  ]),
                  pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                    pw.Text('SCORE: ${c['risk_score']}%', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
                    pw.Text('Clinical agreement: ${c['confidence']}', style: pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                  ]),
                ],
              ),
            ),

            pw.SizedBox(height: 25),

            // 3. Clinical Findings Sections
            pw.Text('I. CLINICAL FINDINGS', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
            pw.SizedBox(height: 8),
            pw.TableHelper.fromTextArray(
              context: context,
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
              cellStyle: const pw.TextStyle(fontSize: 9),
              headers: ['Section', 'Clinical Parameters', 'Finding'],
              data: [
                ['Demographics', 'Smoking Status', demo['smokingStatus'] ?? 'N/A'],
                ['Demographics', 'Tobacco / Alcohol', '${demo['smokelessTobacco'] == true ? "Yes" : "No"} / ${demo['alcohol'] ?? "No"}'],
                ['History', 'Lesion Duration', lesion['duration'] ?? 'N/A'],
                ['History', 'Onset / Pain', '${lesion['onset'] ?? "N/A"} / ${lesion['pain'] ?? "No"}'],
                ['Exam', 'Anatomical Site', exam['site']?.toString().replaceAll('⚠️','').trim() ?? 'N/A'],
                ['Exam', 'Size / Induration', '${exam['size'] ?? 0}mm / ${exam['induration'] == true ? "Yes" : "No"}'],
                ['Assoc.', 'Lymph Nodes', assoc['lymphPalpable'] == true ? "Palpable" : "Not Palpable"],
              ],
            ),

            pw.SizedBox(height: 25),

            // 4. AI Analysis Factors
            pw.Text('II. AI RISK LOGIC & KEY FACTORS', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
            pw.SizedBox(height: 8),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: factors.map<pw.Widget>((f) => pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 4),
                child: pw.Bullet(text: f.toString(), style: const pw.TextStyle(fontSize: 9)),
              )).toList(),
            ),

            pw.SizedBox(height: 25),

            // 5. Recommendations
            pw.Text('III. RECOMMENDATIONS & PLAN', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
            pw.SizedBox(height: 8),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300)),
              child: pw.Text(c['biopsy_recommendation'] ?? 'Monitor and review in 2 weeks.', style: const pw.TextStyle(fontSize: 10)),
            ),

            pw.SizedBox(height: 40),

            // 6. Signature
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(children: [
                  pw.Container(width: 150, decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.black)))),
                  pw.SizedBox(height: 5),
                  pw.Text('Attending Clinician', style: const pw.TextStyle(fontSize: 10)),
                  pw.Text('Dr. ${c['doctor_name'] ?? 'N/A'}', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                ]),
                pw.Column(children: [
                  pw.Container(width: 150, decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.black)))),
                  pw.SizedBox(height: 5),
                  pw.Text('HOD / Department Stamp', style: const pw.TextStyle(fontSize: 10)),
                ]),
              ],
            ),

            pw.SizedBox(height: 20),
            pw.Text('NOTE: This is an AI-assisted diagnostic tool. Results must be correlated with histopathological findings for definitive diagnosis.', 
                style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600, fontStyle: pw.FontStyle.italic)),
          ];
        },
      ),
    );

    // Android can request the same pages again when print options change.
    final bytes = await doc.save();
    if (download) {
      try {
        await const MethodChannel('oral_ulcer_ai/reports').invokeMethod<void>(
          'download', {'caseId': c['id'], 'pdf': bytes},
        );
        return true;
      } on MissingPluginException {
        // Before Android 10, use the system print dialog's Save as PDF.
      }
    }
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => bytes,
      name: 'Clinical_Report_$patientId.pdf',
    );
    return false;
  }

  pw.Widget _pdfLabelValue(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 4),
      child: pw.RichText(text: pw.TextSpan(children: [
        pw.TextSpan(text: '$label: ', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
        pw.TextSpan(text: value, style: const pw.TextStyle(fontSize: 10)),
      ])),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────
  String _bool(dynamic v) => v == true ? 'Yes' : 'No';
}
