import '../case_report.dart';
import '../design.dart';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../db/local_db.dart';
import '../db/session.dart';

class WebAnalyticsPage extends StatefulWidget {
  const WebAnalyticsPage({super.key});

  @override
  State<WebAnalyticsPage> createState() => _WebAnalyticsPageState();
}

class _WebAnalyticsPageState extends State<WebAnalyticsPage> {
  List<Map<String, dynamic>> _allCases = [];
  bool _loading = true;
  int? _pingLatency;
  String _licenseNo = '';
  final List<Map<String, dynamic>> _savedAudits = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final raw = await LocalDb.instance.getCases(
      Session.instance.doctorId,
      completed: true,
    );
    final Map<String, Map<String, dynamic>> uniqueMap = {};
    for (var c in raw) {
      if (c['status'] != 'Completed' || c['risk_category'] == 'ERROR') continue;
      final pid = c['patient_id']?.toString() ?? 'unknown';
      if (!uniqueMap.containsKey(pid)) {
        uniqueMap[pid] = c;
      }
    }
    final cases = uniqueMap.values.toList();
    final latency = await LocalDb.instance.pingServer();
    final prefs = await SharedPreferences.getInstance();
    final license = prefs.getString('pref_license_no') ?? '';

    if (mounted) {
      setState(() {
        _allCases = cases;
        _pingLatency = latency;
        _licenseNo = license;
        _loading = false;
      });
    }
  }

  Future<void> _generateReportPdf() async {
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
                reportHeading('Screening activity report'),
                pw.SizedBox(height: 20),
                pw.Text('Clinician Name: ${Session.instance.displayName}'),
                pw.Text('License Number: $_licenseNo'),
                pw.Text(
                  'Date Generated: ${DateTime.now().toLocal().toString().split(".")[0]}',
                ),
                pw.SizedBox(height: 20),
                pw.Text(
                  'Screening summary',
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 15,
                    color: const PdfColor.fromInt(0xFF641832),
                  ),
                ),
                pw.SizedBox(height: 8),
                pw.Bullet(text: 'Total patients screened: ${_allCases.length}'),
                pw.Bullet(
                  text:
                      'High-risk cases detected: ${_allCases.where((c) => (c['risk_category'] ?? '').toString().toUpperCase().contains('HIGH')).length}',
                ),
              ],
            ),
          );
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => doc.save(),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Center(
        child: EqualizerBars(
          color: context.palette.brand,
          semanticsLabel: 'Loading analytics',
        ),
      );
    }

    final total = _allCases.length;
    final high = _allCases
        .where(
          (c) => (c['risk_category'] ?? '').toString().toUpperCase().contains(
            'HIGH',
          ),
        )
        .length;
    final moderate = _allCases
        .where(
          (c) =>
              (c['risk_category'] ?? '').toString().toUpperCase().contains(
                'INTERMEDIATE',
              ) ||
              (c['risk_category'] ?? '').toString().toUpperCase().contains(
                'MODERATE',
              ),
        )
        .length;
    final low = total - high - moderate;

    return SingleChildScrollView(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 720 ? 14 : 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Screening trends', style: context.palette.header),
                ],
              ),
              ReportAction(
                label: 'Export report',
                icon: Icons.picture_as_pdf_outlined,
                onPressed: _generateReportPdf,
              ),
            ],
          ),
          const SizedBox(height: 26),

          // Two-column responsive layout
          ClinicalColumns(
            minWidth: 900,
            children: [
              // Left Column: Pie Chart and Statistics
              Expanded(
                flex: 12,
                child: Column(
                  children: [
                    _buildChartCard(total, high, moderate, low),
                    const SizedBox(height: 20),
                    _buildLatencyCard(),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              // Right Column: License settings and general stats
              Expanded(
                flex: 11,
                child: Column(
                  children: [
                    _buildLicenseCard(),
                    const SizedBox(height: 20),
                    _buildAuditsCard(),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChartCard(int total, int high, int moderate, int low) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLead('Cases by risk', icon: Icons.donut_large_rounded),
          const SizedBox(height: 22),
          if (total == 0)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Text(
                'Screening results will appear here after your first assessment.',
                style: TextStyle(color: palette.secondary, height: 1.4),
              ),
            )
          else
            ClinicalColumns(
              minWidth: 424,
              alignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: SizedBox(
                    height: 194,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox.square(
                          dimension: 186,
                          child: PieChart(
                            PieChartData(
                              startDegreeOffset: -90,
                              sectionsSpace: 3,
                              centerSpaceRadius: 61,
                              sections: [
                                for (final (value, color) in [
                                  (high, palette.high),
                                  (moderate, palette.intermediate),
                                  (low, palette.low),
                                ])
                                  if (value > 0)
                                    PieChartSectionData(
                                      color: color,
                                      value: value.toDouble(),
                                      radius: 26,
                                      showTitle: false,
                                    ),
                              ],
                            ),
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 420),
                          ),
                        ),
                        SizedBox(
                          width: 96,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '$total',
                                  style: palette.header.copyWith(fontSize: 30),
                                ),
                                Text(
                                  'Cases',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: palette.secondary,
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
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildChartLegend(
                        palette.high,
                        'High Risk Cases ($high)',
                      ),
                      const SizedBox(height: 14),
                      _buildChartLegend(
                        palette.intermediate,
                        'Intermediate ($moderate)',
                      ),
                      const SizedBox(height: 14),
                      _buildChartLegend(palette.low, 'Low Risk Cases ($low)'),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildChartLegend(Color color, String label) {
    return Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              color: context.palette.ink,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLatencyCard() {
    final palette = context.palette;
    final delay = _pingLatency;
    final isOnline = delay != null;
    final delayText = isOnline ? '$delay ms' : 'Offline';
    final delayColor = isOnline
        ? (delay < 150 ? palette.low : palette.intermediate)
        : palette.high;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      width: double.infinity,
      child: Wrap(
        spacing: 16,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: delayColor.withAlpha((255 * 0.08).round()),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.network_ping_rounded,
                  color: delayColor,
                  size: 24,
                ),
              ),
              const SizedBox(width: 20),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Server response time',
                      style: TextStyle(
                        color: palette.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Text(
            delayText,
            style: TextStyle(
              color: delayColor,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLicenseCard() {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLead('Dental registration', icon: Icons.badge_outlined),
          const SizedBox(height: 8),
          Text(
            'Enter your dental registration number.',
            style: TextStyle(color: palette.secondary, fontSize: 13),
          ),
          const SizedBox(height: 28),
          Text(
            'Dental Council License Registration',
            style: TextStyle(
              color: palette.ink,
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: palette.paper,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.line),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Icon(Icons.badge_outlined, color: palette.brand, size: 20),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    _licenseNo,
                    style: TextStyle(
                      color: palette.ink,
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _showEditLicenseDialog,
                  icon: Icon(
                    Icons.edit_outlined,
                    color: palette.secondary,
                    size: 18,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showEditLicenseDialog() {
    final ctrl = TextEditingController(text: _licenseNo);
    showClinicalDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: context.palette.paper,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'Update Dental License',
            style: TextStyle(
              color: context.palette.ink,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          content: TextField(
            controller: ctrl,
            style: TextStyle(color: context.palette.ink),
            decoration: InputDecoration(
              hintText: 'Enter Registration License No.',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                'Cancel',
                style: TextStyle(color: context.palette.secondary),
              ),
            ),
            ElevatedButton(
              onPressed: () async {
                final val = ctrl.text.trim();
                if (val.isNotEmpty) {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setString('pref_license_no', val);
                  if (!mounted) return;
                  setState(() => _licenseNo = val);
                }
                if (context.mounted) Navigator.pop(context);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: context.palette.action,
              ),
              child: const Text('Save', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  Widget _buildAuditsCard() {
    final palette = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'System Access Logs & Audits',
            style: TextStyle(
              color: palette.ink,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Activity recorded in this browser.',
            style: TextStyle(color: palette.secondary, fontSize: 13),
          ),
          const SizedBox(height: 20),
          if (_savedAudits.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  'No activity recorded in this browser.',
                  style: TextStyle(color: palette.secondary, fontSize: 13),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
