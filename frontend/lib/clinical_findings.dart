import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'db/local_db.dart';
import 'design.dart';

typedef ClinicalSection = ({String title, Map<String, String> fields});

// Both detail screens use the same labels, values and conditional fields.
List<ClinicalSection> clinicalSections(Object? raw) {
  Map<String, dynamic> data = {};
  try {
    final decoded = raw is String ? jsonDecode(raw) : raw;
    if (decoded is Map<String, dynamic>) data = decoded;
  } on FormatException {
    // Keep the assessment readable even when older records lack valid details.
  }

  Map section(String key) => data[key] is Map ? data[key] as Map : const {};
  String value(Object? input, [String unit = '']) {
    final text = input?.toString().trim() ?? '';
    if (text.isEmpty) return 'N/A';
    if (text.toLowerCase() == 'true') return 'Yes';
    if (text.toLowerCase() == 'false') return 'No';
    return '$text$unit';
  }

  final demo = section('demographics');
  final history = section('lesionHistory');
  final exam = section('clinicalExam');
  final findings = section('associatedFindings');
  final smoking = value(demo['smokingStatus']);
  final palpable = value(findings['lymphPalpable']);
  return [
    (
      title: 'A · Patient Demographics',
      fields: {
        'Smoking Status': smoking,
        if (!const {'No', 'None', 'N/A'}.contains(smoking)) ...{
          'Smoking Duration': value(demo['smokingDuration'], ' yrs'),
          'Frequency': value(demo['smokingFrequency']),
        },
        'Smokeless Tobacco': value(demo['smokelessTobacco']),
        'Alcohol Use': value(demo['alcohol']),
        'Diabetes': value(demo['diabetes']),
        'Immunocompromised': value(demo['immunocompromised']),
        'Autoimmune': value(demo['autoimmune']),
        'Steroids': value(demo['steroids']),
        'Chemotherapy': value(demo['chemotherapy']),
        'Immunosuppressants': value(demo['immunosuppressants']),
      },
    ),
    (
      title: 'B · Lesion History',
      fields: {
        'Duration': value(history['duration']),
        'Onset': value(history['onset']),
        'Recurrence': value(history['recurrence']),
        'Pain': value(history['pain']),
        'Healing Pattern': value(history['healingPattern']),
      },
    ),
    (
      title: 'C · Clinical Examination',
      fields: {
        'Anatomical Site': value(exam['site']).replaceAll('⚠️', '').trim(),
        'Lesion Size': value(exam['size'], ' mm'),
        'Shape': value(exam['shape']),
        'Margins': value(exam['margins']),
        'Edge Type': value(exam['edge']).replaceAll('(Risk ⚠️)', '').trim(),
        'Induration': value(exam['induration']),
        'Bleeding on Touch': value(exam['bleeding']),
      },
    ),
    (
      title: 'D · Associated Findings',
      fields: {
        'Lymph Node Palpable': palpable,
        if (palpable.toLowerCase() == 'yes') ...{
          'Node Tender': value(findings['tender']),
          'Node Mobility': value(findings['nodeMobility']),
        },
        'Paraesthesia': value(findings['paraesthesia']),
        'Weight Loss': value(findings['weightLoss']),
        'Fever': value(findings['fever']),
      },
    ),
  ];
}

class PatientRiskTrend extends StatefulWidget {
  const PatientRiskTrend({super.key, required this.patientId});
  final String patientId;

  @override
  State<PatientRiskTrend> createState() => _PatientRiskTrendState();
}

class _PatientRiskTrendState extends State<PatientRiskTrend> {
  late Future<List<Map<String, dynamic>>> _history = LocalDb.instance
      .getPatientHistory(widget.patientId);

  @override
  void didUpdateWidget(PatientRiskTrend oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.patientId != widget.patientId) {
      _history = LocalDb.instance.getPatientHistory(widget.patientId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _history,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const SizedBox.shrink();
        }
        final history = (snap.data ?? const <Map<String, dynamic>>[]).where((
          visit,
        ) {
          final score = visit['risk_score'];
          return visit['status'] == 'Completed' &&
              visit['risk_category'] != 'ERROR' &&
              score is num &&
              score.isFinite &&
              score >= 0 &&
              score <= 100;
        }).toList();
        if (history.isEmpty) {
          return const Text('No completed visit scores available.');
        }
        if (history.length < 2) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: palette.panel,
            child: Text(
              'A trend appears after the second assessment.',
              textAlign: TextAlign.center,
              style: TextStyle(color: palette.secondary, fontSize: 12),
            ),
          );
        }

        final List<FlSpot> spots = [];
        for (int i = 0; i < history.length; i++) {
          final score = (history[i]['risk_score'] as num).toDouble();
          spots.add(FlSpot(i.toDouble(), score));
        }

        return Container(
          height: 200,
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(10, 20, 24, 10),
          decoration: palette.panel,
          child: LineChart(
            LineChartData(
              gridData: const FlGridData(show: false),
              titlesData: const FlTitlesData(
                rightTitles: AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                topTitles: AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 30,
                    interval: 25,
                  ),
                ),
              ),
              borderData: FlBorderData(show: false),
              lineBarsData: [
                LineChartBarData(
                  spots: spots,
                  isCurved: false,
                  color: palette.brand,
                  barWidth: 3,
                  dotData: const FlDotData(show: true),
                  belowBarData: BarAreaData(
                    show: true,
                    color: palette.brand.withAlpha((255 * 0.1).round()),
                  ),
                ),
              ],
              minY: 0,
              maxY: 100,
            ),
          ),
        );
      },
    );
  }
}
