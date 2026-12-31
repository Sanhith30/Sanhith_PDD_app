import 'design.dart';
import 'case_report.dart';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'db/local_db.dart';
import 'db/session.dart';

// Keep the data, controls, charts and report in one place. The web shell
// supplies its own header so it can retain the registration editor.
typedef AnalyticsHeader = Widget Function({
  required String registration,
  required ValueChanged<String> onRegistrationChanged,
  required VoidCallback? onRefresh,
  required Future<void> Function()? onExport,
});

class AnalyticsPage extends StatefulWidget {
  const AnalyticsPage({super.key, this.headerBuilder});

  final AnalyticsHeader? headerBuilder;

  @override
  State<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends State<AnalyticsPage>
    with SingleTickerProviderStateMixin {

  List<Map<String, dynamic>> _allCases = [];
  List<Map<String, dynamic>> _activeCases = [];
  List<Map<String, dynamic>> _beforeSiteFilter = [];
  bool _loading = true;
  bool _loadFailed = false;
  int? _pingLatency;

  // Search & Filter State
  String _selectedRange = 'ALL'; // '7D', '30D', '6M', 'ALL'
  String? _selectedRiskFilter; // null, 'HIGH', 'INTERMEDIATE', 'LOW'
  String _searchQuery = '';
  bool _filterInduration = false;
  bool _filterBleeding = false;
  bool _filterTobacco = false;
  bool _filterBiopsy = false;
  String? _selectedAnatomicalSiteFilter; // null, Buccal Mucosa, etc.

  // UI State
  late AnimationController _fadeCtrl;
  late Animation<double> _fade;
  int _touchedPieIndex = -1;
  final TextEditingController _searchCtrl = TextEditingController();

  // Clinician Details for PDF Report
  String _licenseNo = '';
  List<Offset?> _signaturePoints = [];

  // Saved Audits Log
  List<Map<String, dynamic>> _savedAudits = [];

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
        duration: const Duration(milliseconds: 160), vsync: this)..forward();
    _fade = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _loadData();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    final List<Map<String, dynamic>> raw;
    try {
      raw = await LocalDb.instance.getCases(
        Session.instance.doctorId,
        completed: true,
        reportFailure: true,
      );
    } on FormatException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
      return;
    }

    // Deduplicate: Keep only the latest assessment for each patient
    final Map<String, Map<String, dynamic>> uniqueMap = {};
    for (var c in raw) {
      if (c['status'] != 'Completed' || c['risk_category'] == 'ERROR') continue;
      final pid = c['patient_id']?.toString() ?? 'unknown';
      if (!uniqueMap.containsKey(pid)) {
        Map<String, dynamic> details = {};
        try {
          final decoded = jsonDecode(c['clinical_json']?.toString() ?? '{}');
          if (decoded is Map<String, dynamic>) details = decoded;
        } on FormatException {
          // Older records can have incomplete clinical details.
        }
        uniqueMap[pid] = {...c, '_details': details};
      }
    }
    final cases = uniqueMap.values.toList();

    // 2. Measure API latency
    final latency = LocalDb.instance.pingServer();

    // 3. Load registration/signature preferences
    final prefs = await SharedPreferences.getInstance();
    final license = prefs.getString('pref_license_no') ?? '';
    
    List<Offset?> sigPoints = [];
    final sigStr = prefs.getString('pref_signature_data') ?? '';
    if (sigStr.isNotEmpty) {
      try {
        final List<dynamic> decoded = jsonDecode(sigStr);
        sigPoints = decoded.map((item) {
          if (item == null || (item is Map && item.containsKey('null'))) {
            return null;
          } else {
            return Offset((item['x'] as num).toDouble(), (item['y'] as num).toDouble());
          }
        }).toList();
      } catch (_) {}
    }

    // 4. Load Saved Audits Log
    final auditsJson = prefs.getString(_auditKey) ?? '[]';
    List<Map<String, dynamic>> savedAudits = [];
    try {
      final List<dynamic> decodedAudits = jsonDecode(auditsJson);
      savedAudits = decodedAudits.cast<Map<String, dynamic>>();
    } catch (_) {}

    final ping = await latency;
    if (mounted) {
      setState(() {
        _allCases = cases;
        _applyFilters();
        _pingLatency = ping;
        _licenseNo = license;
        _signaturePoints = sigPoints;
        _savedAudits = savedAudits;
        _loading = false;
      });
    }
  }

  String get _auditKey => 'pref_saved_audit_logs_${Session.instance.doctorId}';

  Future<void> _saveAuditLogEntry(Map<String, dynamic> entry) async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    _savedAudits.insert(0, entry);
    // Keep last 10 audits
    if (_savedAudits.length > 10) {
      _savedAudits = _savedAudits.sublist(0, 10);
    }
    await prefs.setString(_auditKey, jsonEncode(_savedAudits));
    if (mounted) setState(() {});
  }

  // ─────────────────────────────────────────────────────────────────────────────
  //  DATA FILTERING LOGIC
  // ─────────────────────────────────────────────────────────────────────────────

  List<Map<String, dynamic>> get _rangeFilteredCases {
    final now = DateTime.now();
    return _allCases.where((c) {
      final ms = (c['created_at'] as num?)?.toInt() ?? 0;
      final date = DateTime.fromMillisecondsSinceEpoch(ms);
      final diff = now.difference(date).inDays;

      if (_selectedRange == '7D') return diff <= 7;
      if (_selectedRange == '30D') return diff <= 30;
      if (_selectedRange == '6M') return diff <= 180;
      return true;
    }).toList();
  }

  void _updateFilters(VoidCallback change) {
    setState(() {
      change();
      _applyFilters();
    });
  }

  String _site(Map<String, dynamic> record) {
    final exam = record['_details']['clinicalExam'];
    final value = exam is Map ? exam['site'] : null;
    return (value ?? 'Unknown').toString().replaceAll('⚠️', '').trim();
  }

  void _applyFilters() {
    _beforeSiteFilter = _rangeFilteredCases.where((c) {
      // 1. Risk Filter
      if (_selectedRiskFilter != null) {
        final cat = (c['risk_category'] ?? '').toString().toUpperCase();
        if (!cat.contains(_selectedRiskFilter!)) return false;
      }

      // 2. Search Query Filter
      if (_searchQuery.isNotEmpty) {
        final name = (c['patient_name'] ?? '').toString().toLowerCase();
        final id = (c['patient_id'] ?? '').toString().toLowerCase();
        final query = _searchQuery.toLowerCase();
        if (!name.contains(query) && !id.contains(query)) return false;
      }

      final clinical = c['_details'];
      final demo = clinical['demographics'] ?? {};
      final exam = clinical['clinicalExam'] ?? {};

      if (_filterInduration) {
        final induration = exam['induration'] == true || exam['induration'] == 'Yes';
        if (!induration) return false;
      }

      if (_filterBleeding) {
        final bleeding = exam['bleeding'] == true || exam['bleeding'] == 'Yes';
        if (!bleeding) return false;
      }

      if (_filterTobacco) {
        final smoking = demo['smokingStatus'] ?? 'No';
        final smokeless = demo['smokelessTobacco'] == true || demo['smokelessTobacco'] == 'Yes';
        final hasTobacco = (smoking != 'No' && smoking != 'None') || smokeless;
        if (!hasTobacco) return false;
      }

      if (_filterBiopsy) {
        final recommendation = (c['biopsy_recommendation'] ?? '').toString().toLowerCase();
        if (!recommendation.contains('biopsy')) return false;
      }

      return true;
    }).toList();

    final site = _selectedAnatomicalSiteFilter;
    _activeCases = site == null
        ? _beforeSiteFilter
        : _beforeSiteFilter.where((c) => _site(c) == site).toList();
  }

  int get _total => _activeCases.length;
  int _riskCount(String r) => _activeCases
      .where((c) => (c['risk_category'] ?? '').toString().toUpperCase().contains(r))
      .length;

  // ─────────────────────────────────────────────────────────────────────────────
  //  METRICS CALCULATIONS
  // ─────────────────────────────────────────────────────────────────────────────

  // Agreement between available clinical and visual scores at the same threshold.
  double? get _agreementRate {
    final cases = _activeCases.where((c) => c['clinical_score'] is num && c['visual_score'] is num).toList();
    if (cases.isEmpty) return null;
    int matches = 0;
    for (final c in cases) {
      final cScore = (c['clinical_score'] as num?)?.toDouble() ?? 0.0;
      final vScore = (c['visual_score'] as num?)?.toDouble() ?? 0.0;
      final bothHigh = cScore >= 50.0 && vScore >= 50.0;
      final bothLow = cScore < 50.0 && vScore < 50.0;
      if (bothHigh || bothLow) matches++;
    }
    return (matches / cases.length) * 100.0;
  }

  // Monthly breakdown
  List<int> get _monthly {
    final now = DateTime.now();
    final counts = List<int>.filled(6, 0);
    for (final c in _activeCases) {
      final ms = (c['created_at'] as num?)?.toInt() ?? 0;
      final dt = DateTime.fromMillisecondsSinceEpoch(ms);
      final diff = (now.year * 12 + now.month) - (dt.year * 12 + dt.month);
      if (diff >= 0 && diff < 6) counts[5 - diff]++;
    }
    return counts;
  }

  List<String> get _monthLabels {
    final now = DateTime.now();
    const n = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return List.generate(6, (i) => n[((now.month - 5 + i - 1) % 12 + 12) % 12]);
  }

  // Top Anatomical Sites frequency
  Map<String, int> get _sites {
    final m = <String, int>{};
    for (final c in _activeCases) {
      final site = _site(c);
      m[site] = (m[site] ?? 0) + 1;
    }
    return m;
  }

  // Patient Demographics (Age)
  Map<String, int> get _ageGroups {
    final m = {'<20': 0, '20-40': 0, '40-60': 0, '60+': 0};
    for (final c in _activeCases) {
      final ageVal = c['patient_age'];
      final age = int.tryParse(ageVal?.toString() ?? '');
      if (age == null || age < 0) continue;
      if (age < 20) {
        m['<20'] = m['<20']! + 1;
      } else if (age <= 40) {
        m['20-40'] = m['20-40']! + 1;
      } else if (age <= 60) {
        m['40-60'] = m['40-60']! + 1;
      } else {
        m['60+'] = m['60+']! + 1;
      }
    }
    return m;
  }

  // Patient Demographics (Gender)
  Map<String, int> get _genders {
    final m = {'Male': 0, 'Female': 0, 'Other': 0};
    for (final c in _activeCases) {
      final sex = (c['patient_sex'] ?? 'Other').toString().trim().toLowerCase();
      if (sex.startsWith('m')) {
        m['Male'] = m['Male']! + 1;
      } else if (sex.startsWith('f')) {
        m['Female'] = m['Female']! + 1;
      } else {
        m['Other'] = m['Other']! + 1;
      }
    }
    return m;
  }

  // Habit Correlation (Risk vs Habits)
  Map<String, List<int>> get _habitRiskCorrelation {
    int habitsHigh = 0;
    int habitsLow = 0;
    int noHabitsHigh = 0;
    int noHabitsLow = 0;

    for (final c in _activeCases) {
      bool hasHabits = false;
      try {
        final cd = c['_details'];
        final demo = cd['demographics'] ?? {};
        final smoking = demo['smokingStatus'] ?? 'No';
        final smokeless = demo['smokelessTobacco'] == true || demo['smokelessTobacco'] == 'Yes';
        final alcohol = demo['alcohol'] ?? 'No';
        hasHabits = (smoking != 'No' && smoking != 'None') || smokeless || (alcohol != 'No' && alcohol != 'None');
      } catch (_) {}

      final isHigh = (c['risk_category'] ?? '').toString().toUpperCase().contains('HIGH');
      if (hasHabits) {
        if (isHigh) {
          habitsHigh++;
        } else {
          habitsLow++;
        }
      } else {
        if (isHigh) {
          noHabitsHigh++;
        } else {
          noHabitsLow++;
        }
      }
    }
    return {
      'Habits': [habitsHigh, habitsLow],
      'No Habits': [noHabitsHigh, noHabitsLow]
    };
  }

  // Healing Regression
  List<double> get _regressionTrend {
    final Map<String, List<Map<String, dynamic>>> group = {};
    for (final c in _allCases) {
      if (c['status'] != 'Completed' || c['risk_category'] == 'ERROR') continue;
      final pid = c['patient_id']?.toString() ?? '';
      if (pid.isNotEmpty) {
        group.putIfAbsent(pid, () => []).add(c);
      }
    }

    final followUps = group.values.where((list) => list.length > 1).toList();
    if (followUps.isEmpty) return [];

    final List<List<double>> visits = [[], [], []];
    for (final list in followUps) {
      final sorted = List<Map<String, dynamic>>.from(list);
      sorted.sort((a, b) {
        final aMs = (a['created_at'] as num?)?.toInt() ?? 0;
        final bMs = (b['created_at'] as num?)?.toInt() ?? 0;
        return aMs.compareTo(bMs);
      });
      for (int i = 0; i < sorted.length && i < 3; i++) {
        visits[i].add((sorted[i]['risk_score'] as num?)?.toDouble() ?? 0.0);
      }
    }

    return visits
        .map((scores) => scores.isEmpty ? 0.0 : scores.reduce((a, b) => a + b) / scores.length)
        .toList();
  }

  // Action Analysis
  Map<String, int> get _actionsDistribution {
    final m = {'Biopsy Referral': 0, 'Follow-up': 0, 'Other': 0};
    for (final c in _activeCases) {
      final recommendation = (c['biopsy_recommendation'] ?? '').toString().toLowerCase();
      if (recommendation.contains('biopsy')) {
        m['Biopsy Referral'] = m['Biopsy Referral']! + 1;
      } else if (recommendation.contains('follow') || recommendation.contains('review')) {
        m['Follow-up'] = m['Follow-up']! + 1;
      } else {
        m['Other'] = m['Other']! + 1;
      }
    }
    return m;
  }

  // Clinical Risk Factor Weightage (Feature Importance) inside High Risk Cases
  Map<String, double> get _riskFactorWeights {
    final highRiskCases = _activeCases.where((c) {
      return (c['risk_category'] ?? '').toString().toUpperCase().contains('HIGH');
    }).toList();

    if (highRiskCases.isEmpty) {
      return {'Induration': 0.0, 'Bleeding': 0.0, 'Lymph Nodes': 0.0, 'Smoking': 0.0, 'Irregular Margins': 0.0};
    }

    double indurationCount = 0;
    double bleedingCount = 0;
    double lymphCount = 0;
    double smokingCount = 0;
    double marginsCount = 0;

    for (final c in highRiskCases) {
      try {
        final cd = c['_details'];
        final demo = cd['demographics'] ?? {};
        final exam = cd['clinicalExam'] ?? {};
        final assoc = cd['associatedFindings'] ?? {};

        if (exam['induration'] == true || exam['induration'] == 'Yes') indurationCount++;
        if (exam['bleeding'] == true || exam['bleeding'] == 'Yes') bleedingCount++;
        if (assoc['lymphPalpable'] == true || assoc['lymphPalpable'] == 'Yes') lymphCount++;
        final smoking = demo['smokingStatus'] ?? 'No';
        if (smoking != 'No' && smoking != 'None') smokingCount++;
        if (exam['margins']?.toString().toLowerCase().contains('irregular') ?? false) marginsCount++;
      } catch (_) {}
    }

    final totalHigh = highRiskCases.length.toDouble();
    return {
      'Induration': (indurationCount / totalHigh) * 100.0,
      'Bleeding': (bleedingCount / totalHigh) * 100.0,
      'Lymph Nodes': (lymphCount / totalHigh) * 100.0,
      'Smoking': (smokingCount / totalHigh) * 100.0,
      'Irregular Margins': (marginsCount / totalHigh) * 100.0,
    };
  }

  // Clinical agreement Score Distribution histogram
  Map<String, int> get _confidenceBins {
    final m = {'<80%': 0, '80-90%': 0, '90-95%': 0, '95-100%': 0};
    for (final c in _activeCases) {
      final confStr = (c['confidence'] ?? '').toString().replaceAll('%', '').trim();
      final conf = double.tryParse(confStr);
      if (conf == null || !conf.isFinite || conf < 0 || conf > 100) continue;
      if (conf < 80.0) {
        m['<80%'] = m['<80%']! + 1;
      } else if (conf < 90.0) {
        m['80-90%'] = m['80-90%']! + 1;
      } else if (conf < 95.0) {
        m['90-95%'] = m['90-95%']! + 1;
      } else {
        m['95-100%'] = m['95-100%']! + 1;
      }
    }
    return m;
  }

  // ─────────────────────────────────────────────────────────────────────────────
  //  UI WIDGET BUILDERS
  // ─────────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final header = widget.headerBuilder;
    final inset = header != null && MediaQuery.sizeOf(context).width >= 720 ? 32.0 : 16.0;
    return Scaffold(
      backgroundColor: context.palette.paper,
      body: FadeTransition(
        opacity: _fade,
        child: CustomScrollView(
          slivers: [
            if (header == null)
              _appBar()
            else
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(inset, inset, inset, 4),
                  child: header(
                    registration: _licenseNo,
                    onRegistrationChanged: (value) => setState(() => _licenseNo = value),
                    onRefresh: _loading ? null : _loadData,
                    onExport: _canExport ? _exportPdfReport : null,
                  ),
                ),
              ),
            if (_loading)
              SliverFillRemaining(
                child: Center(
                  child: EqualizerBars(color: context.palette.brand, semanticsLabel: 'Loading analytics'),
                ),
              )
            else if (_loadFailed)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('Could not load completed cases.'),
                    TextButton.icon(
                      icon: const Icon(Icons.refresh),
                      onPressed: _loadData,
                      label: const Text('Try again'),
                    ),
                  ],
                ),
              )
            else if (_allCases.isEmpty)
              SliverFillRemaining(hasScrollBody: false, child: _empty())
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(inset, 16, inset, 88),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    _searchAndFilters(),
                    const SizedBox(height: 16),
                    _rangeSelector(),
                    const SizedBox(height: 16),
                    _statsDashboard(),
                    const SizedBox(height: 16),
                    if (_activeCases.isEmpty)
                      _emptyFilterResults()
                    else ...[
                      _agreementAndSyncSection(),
                      const SizedBox(height: 16),
                      ClinicalColumns(minWidth: 800, children: [
                        Expanded(child: _interactiveAnatomicalHeatmap()),
                        const SizedBox(width: 18),
                        Expanded(child: _demographicsCard()),
                      ]),
                      const SizedBox(height: 16),
                      ClinicalColumns(minWidth: 800, children: [
                        Expanded(child: _interactivePieCard()),
                        const SizedBox(width: 18),
                        Expanded(child: _interactiveBarCard()),
                      ]),
                      if (_regressionTrend.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _regressionCard(),
                      ],
                      const SizedBox(height: 16),
                      ClinicalColumns(minWidth: 800, children: [
                        Expanded(child: _riskFactorWeightageCard()),
                        const SizedBox(width: 18),
                        Expanded(child: _confidenceHistogramCard()),
                      ]),
                      const SizedBox(height: 16),
                      ClinicalColumns(minWidth: 800, children: [
                        Expanded(child: _habitCorrelationCard()),
                        const SizedBox(width: 18),
                        Expanded(child: _topSites()),
                      ]),
                      const SizedBox(height: 16),
                      ClinicalColumns(minWidth: 800, children: [
                        Expanded(child: _actionsCard()),
                        const SizedBox(width: 18),
                        Expanded(child: _savedAuditsTimelineLog()),
                      ]),
                    ],
                  ]),
                ),
              ),
          ],
        ),
      ),
    );
  }

  bool get _canExport => !_loading && !_loadFailed && _activeCases.isNotEmpty;

  SliverAppBar _appBar() {
    return SliverAppBar(
      pinned: true,
      toolbarHeight: 66,
      backgroundColor: context.palette.action,
      elevation: 0,
      leading: Navigator.canPop(context)
          ? IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 18),
              onPressed: () => Navigator.pop(context),
            )
          : null,
      title: const Text(
        'Caseload Insights',
        style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700),
      ),
      actions: [
        IconButton(
          tooltip: 'Refresh analytics',
          icon: const Icon(Icons.refresh, color: Colors.white),
          onPressed: _loading ? null : _loadData,
        ),
        if (_canExport)
          ReportAction(
            label: 'Export PDF Report', iconOnly: true, foreground: Colors.white,
            icon: Icons.print_rounded,
            onPressed: _exportPdfReport,
          ),
      ],
      flexibleSpace: DecoratedBox(decoration: context.palette.cover),
    );
  }

  Widget _empty() => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.bar_chart_rounded, size: 80, color: context.palette.secondary.withAlpha((255 * 0.25).round())),
            const SizedBox(height: 16),
            Text(
              'No diagnostic logs found',
              style: TextStyle(color: context.palette.secondary, fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'Complete an assessment to see trends here.',
              style: TextStyle(color: context.palette.secondary, fontSize: 12),
            ),
          ],
        ),
      );

  Widget _emptyFilterResults() {
    final palette = context.palette;
    return _card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: palette.brand.withAlpha((255 * 0.08).round()),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.filter_list_off_rounded,
                size: 48,
                color: palette.brand,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'No matching cases',
              style: TextStyle(
                color: palette.ink,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Change your search or clear a filter.',
              style: TextStyle(
                color: palette.secondary,
                fontSize: 12.5,
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: () {
                _updateFilters(() {
                  _selectedRange = 'ALL';
                  _searchCtrl.clear();
                  _searchQuery = '';
                  _filterInduration = false;
                  _filterBleeding = false;
                  _filterTobacco = false;
                  _filterBiopsy = false;
                  _selectedRiskFilter = null;
                  _selectedAnatomicalSiteFilter = null;
                });
              },
              icon: const Icon(Icons.refresh_rounded, color: Colors.white, size: 18),
              label: const Text(
                'Reset All Filters',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: palette.action,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: palette.gold, width: 1),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _searchAndFilters() {
    final palette = context.palette;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            decoration: BoxDecoration(
              color: palette.paper,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.line),
            ),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (val) {
                _updateFilters(() {
                  _searchQuery = val.trim();
                });
              },
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: "Search patient name or ID...",
                hintStyle: TextStyle(color: palette.secondary, fontSize: 13),
                prefixIcon: Icon(Icons.search_rounded, color: palette.secondary, size: 18),
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(spacing:8, runSpacing:4, children: [
                _filterChip("Indurated", _filterInduration, (val) => _updateFilters(() => _filterInduration = val)),
                _filterChip("Bleeding", _filterBleeding, (val) => _updateFilters(() => _filterBleeding = val)),
                _filterChip("Tobacco Habit", _filterTobacco, (val) => _updateFilters(() => _filterTobacco = val)),
                _filterChip("Biopsy Referral", _filterBiopsy, (val) => _updateFilters(() => _filterBiopsy = val)),
              ]),
        ],
      ),
    );
  }

  Widget _filterChip(String label, bool active, ValueChanged<bool> onChanged) {
    final palette = context.palette;
    return FilterChip(
      label: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
      selected: active,
      onSelected: onChanged,
      selectedColor: palette.action,
      checkmarkColor: Colors.white,
      labelStyle: TextStyle(color: active ? Colors.white : palette.ink),
      backgroundColor: palette.paper,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: active ? palette.action : palette.line),
      ),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _rangeSelector() {
    final palette = context.palette;
    return Container(
      width: double.infinity,
      decoration: palette.panel,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(
            "TIME FILTER",
            style: TextStyle(color: palette.secondary, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.5),
          ),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: '7D', label: Text('7D', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
              ButtonSegment(value: '30D', label: Text('30D', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
              ButtonSegment(value: '6M', label: Text('6M', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
              ButtonSegment(value: 'ALL', label: Text('ALL', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
            ],
            selected: {_selectedRange},
            onSelectionChanged: (Set<String> sel) {
              _updateFilters(() {
                _selectedRange = sel.first;
              });
            },
            style: SegmentedButton.styleFrom(
              backgroundColor: palette.paper,
              selectedBackgroundColor: palette.action,
              selectedForegroundColor: Colors.white,
              foregroundColor: palette.ink,
              visualDensity: VisualDensity.compact,
            ),
            showSelectedIcon: false,
          ),
        ],
      ),
    );
  }

  Widget _statsDashboard() {
    final palette = context.palette;
    final h = _riskCount('HIGH');
    final m = _riskCount('INTERMEDIATE');
    final l = _riskCount('LOW');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_selectedRiskFilter != null || _selectedAnatomicalSiteFilter != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    "Filters: ${_selectedRiskFilter ?? 'ALL'} Risk | ${_selectedAnatomicalSiteFilter ?? 'ALL'} Site",
                    style: TextStyle(color: palette.brand, fontSize: 12, fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                GestureDetector(
                  onTap: () => _updateFilters(() {
                    _selectedRiskFilter = null;
                    _selectedAnatomicalSiteFilter = null;
                  }),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: palette.brand.withAlpha((255 * 0.08).round()), borderRadius: BorderRadius.circular(8)),
                    child: Text("Clear Filters", style: TextStyle(color: palette.brand, fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ClinicalColumns(
          minWidth: 600, gap: 10,
          children: [
            Expanded(child: Row(children: [
              _statBox(_total.toString(), 'Total cases', palette.action, Colors.white, null),
              const SizedBox(width: 10),
              _statBox(h.toString(), 'High risk', palette.tone(const Color(0xFFFCECED), palette.highSurface), palette.high, 'HIGH'),
            ])),
            const SizedBox(width: 10),
            Expanded(child: Row(children: [
              _statBox(m.toString(), 'Medium risk', palette.intermediateSurface, palette.intermediate, 'INTERMEDIATE'),
              const SizedBox(width: 10),
              _statBox(l.toString(), 'Low risk', palette.lowSurface, palette.low, 'LOW'),
            ])),
          ],
        ),
      ],
    );
  }

  Widget _statBox(String val, String label, Color bg, Color fg, String? filter) {
    final active = filter != null && _selectedRiskFilter == filter;
    final ink = active ? context.palette.onAccent : fg;
    return Expanded(child: Semantics(
      selected: filter == null ? null : active,
      child: Material(
        color: active ? fg : bg,
        borderRadius: const BorderRadius.all(Radius.circular(17)),
        child: InkWell(
          borderRadius: const BorderRadius.all(Radius.circular(17)),
          onTap: filter == null ? null : () => _updateFilters(() => _selectedRiskFilter = active ? null : filter),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 15,horizontal: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(val, style: TextStyle(
                  fontSize: 24, height: 1.15, color: ink, fontWeight: FontWeight.w700))),
                if (active) Icon(Icons.check_circle_outline_rounded, size: 19, color: ink),
              ]),
              const SizedBox(height: 6),
              Text(label,style: TextStyle(color: ink,fontSize: 13,fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ),
    ));
  }

  Widget _agreementAndSyncSection() {
    final palette = context.palette;
    return ClinicalColumns(minWidth: 560,
      children: [
        // Agreement Gauge
        Expanded(
          flex: 5,
          child: _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Diagnostic consensus",
                  style: palette.section,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 50,
                          height: 50,
                          child: CircularProgressIndicator(
                            value: (_agreementRate ?? 0) / 100.0,
                            color: palette.gold,
                            backgroundColor: palette.gold.withAlpha((255 * 0.12).round()),
                            strokeWidth: 5,
                          ),
                        ),
                        Text(
                          _agreementRate == null ? 'N/A' : "${_agreementRate!.toStringAsFixed(0)}%",
                          style: TextStyle(color: palette.ink, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        "Clinical and image scores on the same side of 50%.",
                        style: TextStyle(color: palette.secondary, fontSize: 12, height: 1.3),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        // Sync latency checker
        Expanded(
          flex: 4,
          child: _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Server response",
                  style: palette.section,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      _pingLatency != null ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
                      color: _pingLatency != null ? palette.low : palette.high,
                      size: 24,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _pingLatency != null ? "Online: ${_pingLatency}ms" : "Server unavailable",
                            style: TextStyle(
                              color: _pingLatency != null ? palette.low : palette.high,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            "Last server response time.",
                            style: TextStyle(color: palette.secondary, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _interactiveAnatomicalHeatmap() {
    final palette = context.palette;
    // Use the recorded site names so lateral and ventral tongue remain distinct.
    final frequencies = <String, int>{
      for (final name in const [
        'Tongue (Lateral)', 'Tongue (Ventral)', 'Floor of Mouth',
        'Buccal Mucosa', 'Palate', 'Gingiva', 'Lip',
      ]) name: 0,
    };
    for (final c in _beforeSiteFilter) {
      final site = _site(c);
      frequencies[site] = (frequencies[site] ?? 0) + 1;
    }

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("ORAL ANATOMICAL HEATMAP", style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold)),
                    SizedBox(height: 2),
                    Text("Tap a region to filter all caseload metrics", style: TextStyle(color: palette.secondary, fontSize: 12)),
                  ],
                ),
              ),
              Icon(Icons.adjust_rounded, color: palette.brand, size: 20),
            ],
          ),
          const Divider(height: 20),
          LayoutBuilder(
            builder: (context, bounds) {
              final minWidth = MediaQuery.textScalerOf(context).scale(110);
              final columns = ((bounds.maxWidth + 8) / (minWidth + 8)).floor().clamp(1, 4);
              final width = (bounds.maxWidth - 8 * (columns - 1)) / columns;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in frequencies.entries)
                    SizedBox(width: width, child: _siteTile(entry.key, entry.value)),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _siteTile(String site, int count) {
    final palette = context.palette;
    final isFiltered = _selectedAnatomicalSiteFilter == site;

    Color cellColor = palette.paper;
    Color borderCol = palette.line;
    Color txtColor = palette.ink;

    if (isFiltered) {
      cellColor = palette.action;
      borderCol = palette.gold;
      txtColor = Colors.white;
    } else if (count >= 3) {
      cellColor = palette.brand.withAlpha((255 * 0.12).round());
      borderCol = palette.brand;
      txtColor = palette.brand;
    } else if (count > 0) {
      cellColor = palette.gold.withAlpha((255 * 0.15).round());
      borderCol = palette.gold;
      txtColor = palette.ink;
    }

    return InkWell(
      onTap: () {
        _updateFilters(() {
          _selectedAnatomicalSiteFilter = isFiltered ? null : site;
        });
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 82),
        decoration: BoxDecoration(
          color: cellColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderCol, width: isFiltered ? 2.0 : 1.0),
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              site,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: txtColor,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              count == 1 ? '1 case' : '$count cases',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: isFiltered ? palette.gold : palette.secondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _interactivePieCard() {
    final palette = context.palette;
    final h = _riskCount('HIGH');
    final m = _riskCount('INTERMEDIATE');
    final l = _riskCount('LOW');
    final t = math.max(1, h + m + l);

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("DIAGNOSTIC RISK DISTRIBUTION", style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold)),
                    SizedBox(height: 2),
                    Text("Visual classification profiles", style: TextStyle(color: palette.secondary, fontSize: 12)),
                  ],
                ),
              ),
              Icon(Icons.pie_chart_outline_rounded, color: palette.brand, size: 20),
            ],
          ),
          const Divider(height: 24),
          ClinicalColumns(
            minWidth: 365,
            alignment: CrossAxisAlignment.center,
            children: [
              Center(child: SizedBox(
                width: 120,
                height: 120,
                child: PieChart(
                  PieChartData(
                    pieTouchData: PieTouchData(
                      touchCallback: (FlTouchEvent event, pieTouchResponse) {
                        final index = event.isInterestedForInteractions
                            ? pieTouchResponse?.touchedSection?.touchedSectionIndex ?? -1
                            : -1;
                        if (index != _touchedPieIndex) {
                          setState(() => _touchedPieIndex = index);
                        }
                      },
                    ),
                    sectionsSpace: 4,
                    centerSpaceRadius: 28,
                    sections: [
                      PieChartSectionData(
                        color: palette.high,
                        value: h.toDouble(),
                        title: '${((h / t) * 100).round()}%',
                        radius: _touchedPieIndex == 0 ? 24 : 18,
                        titleStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: palette.onAccent),
                      ),
                      PieChartSectionData(
                        color: palette.intermediate,
                        value: m.toDouble(),
                        title: '${((m / t) * 100).round()}%',
                        radius: _touchedPieIndex == 1 ? 24 : 18,
                        titleStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: palette.onAccent),
                      ),
                      PieChartSectionData(
                        color: palette.low,
                        value: l.toDouble(),
                        title: '${((l / t) * 100).round()}%',
                        radius: _touchedPieIndex == 2 ? 24 : 18,
                        titleStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: palette.onAccent),
                      ),
                    ],
                  ),
                ),
              )),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  children: [
                    _legendRow('High Risk', h, t, palette.high),
                    const SizedBox(height: 8),
                    _legendRow('Intermediate', m, t, palette.intermediate),
                    const SizedBox(height: 8),
                    _legendRow('Low Risk', l, t, palette.low),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendRow(String label, int count, int total, Color color) {
    final pct = (count / total * 100).round();
    return Row(
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 8),
        Expanded(child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
        Text('$count ($pct%)', style: TextStyle(color: context.palette.secondary, fontSize: 12, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _interactiveBarCard() {
    final palette = context.palette;
    final counts = _monthly;
    final labels = _monthLabels;
    final maxV = counts.reduce(math.max).toDouble().clamp(1.0, 9999.0);

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("SCREENING RATE VOLUMES", style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold)),
                    SizedBox(height: 2),
                    Text("Assessments count over last 6 months", style: TextStyle(color: palette.secondary, fontSize: 12)),
                  ],
                ),
              ),
              Icon(Icons.bar_chart_rounded, color: palette.brand, size: 20),
            ],
          ),
          const Divider(height: 24),
          SizedBox(
            height: 140,
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: maxV * 1.2,
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => palette.action,
                    tooltipRoundedRadius: 8,
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      return BarTooltipItem(
                        '${rod.toY.round()} Cases',
                        const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                      );
                    },
                  ),
                ),
                gridData: FlGridData(
                  show: true,
                  drawHorizontalLine: true,
                  drawVerticalLine: false,
                  horizontalInterval: (maxV / 4).clamp(1.0, 999.0),
                  getDrawingHorizontalLine: (val) => FlLine(color: palette.line.withAlpha((255 * 0.5).round()), strokeWidth: 0.8),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (val, meta) {
                        final idx = val.toInt();
                        if (idx >= 0 && idx < 6) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(labels[idx], style: TextStyle(color: palette.secondary, fontSize: 12, fontWeight: FontWeight.bold)),
                          );
                        }
                        return const SizedBox();
                      },
                    ),
                  ),
                ),
                barGroups: List.generate(6, (i) {
                  return BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: counts[i].toDouble(),
                        gradient: LinearGradient(
                          colors: [palette.gold, palette.brand],
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                        ),
                        width: 14,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _regressionCard() {
    final palette = context.palette;
    final trend = _regressionTrend;
    if (trend.isEmpty) {
      return const SizedBox();
    }

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("CLINICAL RISK PROGRESSION", style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold)),
                    SizedBox(height: 2),
                    Text("Risk regression trend on patient follow-ups", style: TextStyle(color: palette.secondary, fontSize: 12)),
                  ],
                ),
              ),
              Icon(Icons.show_chart_rounded, color: palette.brand, size: 20),
            ],
          ),
          const Divider(height: 24),
          SizedBox(
            height: 140,
            child: LineChart(
              LineChartData(
                minY: 0.0,
                maxY: 100.0,
                gridData: FlGridData(
                  show: true,
                  horizontalInterval: 25.0,
                  getDrawingHorizontalLine: (val) => FlLine(color: palette.line.withAlpha((255 * 0.5).round()), strokeWidth: 0.8),
                  drawVerticalLine: false,
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 32,
                      getTitlesWidget: (val, meta) => Text('${val.toInt()}%', style: TextStyle(color: palette.secondary, fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (val, meta) {
                        final idx = val.toInt();
                        if (idx >= 0 && idx < trend.length) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text("Visit ${idx + 1}", style: TextStyle(color: palette.secondary, fontSize: 9.5, fontWeight: FontWeight.bold)),
                          );
                        }
                        return const SizedBox();
                      },
                    ),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: List.generate(trend.length, (i) => FlSpot(i.toDouble(), trend[i])),
                    isCurved: true,
                    color: palette.brand,
                    barWidth: 3,
                    dotData: const FlDotData(show: true),
                    belowBarData: BarAreaData(
                      show: true,
                      color: palette.brand.withAlpha((255 * 0.06).round()),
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

  Widget _demographicsCard() {
    final palette = context.palette;
    final ageData = _ageGroups;
    final genderData = _genders;
    final totalDemographics = genderData.values.reduce((a, b) => a + b).clamp(1, 99999);

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("PATIENT DEMOGRAPHICS", style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold)),
                    SizedBox(height: 2),
                    Text("Caseload age & gender distributions", style: TextStyle(color: palette.secondary, fontSize: 12)),
                  ],
                ),
              ),
              Icon(Icons.people_outline_rounded, color: palette.brand, size: 20),
            ],
          ),
          const Divider(height: 24),
          Text("AGE DISTRIBUTION", style: TextStyle(color: palette.secondary, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.0)),
          const SizedBox(height: 12),
          SizedBox(
            height: 100,
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: (ageData.values.reduce(math.max).toDouble() * 1.3).clamp(1.0, 9999.0),
                barTouchData: BarTouchData(enabled: false),
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (val, meta) {
                        final keys = ageData.keys.toList();
                        final idx = val.toInt();
                        if (idx >= 0 && idx < keys.length) {
                          return Text(keys[idx], style: TextStyle(color: palette.secondary, fontSize: 12, fontWeight: FontWeight.bold));
                        }
                        return const SizedBox();
                      },
                    ),
                  ),
                ),
                barGroups: List.generate(ageData.length, (i) {
                  final val = ageData.values.toList()[i];
                  return BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: val.toDouble(),
                        color: palette.gold,
                        width: 16,
                        borderRadius: BorderRadius.circular(4),
                        backDrawRodData: BackgroundBarChartRodData(
                          show: true,
                          toY: (ageData.values.reduce(math.max).toDouble() * 1.3).clamp(1.0, 9999.0),
                          color: palette.line.withAlpha((255 * 0.2).round()),
                        ),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
          const Divider(height: 24),
          Text("GENDER RATIOS", style: TextStyle(color: palette.secondary, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.0)),
          const SizedBox(height: 12),
          _genderRow('Male', genderData['Male']!, totalDemographics, palette.tone(const Color(0xFF2B6CB0), palette.visualScore)),
          const SizedBox(height: 10),
          _genderRow('Female', genderData['Female']!, totalDemographics, palette.tone(const Color(0xFFD53F8C), palette.brand)),
          const SizedBox(height: 10),
          _genderRow('Other', genderData['Other']!, totalDemographics, palette.secondary),
        ],
      ),
    );
  }

  Widget _genderRow(String label, int val, int total, Color color) {
    final pct = val / total;
    return Row(
      children: [
        SizedBox(width: 50, child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 8,
              backgroundColor: context.palette.line.withAlpha((255 * 0.25).round()),
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Container(
          width: 52,
          alignment: Alignment.centerRight,
          child: Text("$val (${(pct * 100).round()}%)", style: TextStyle(color: context.palette.secondary, fontSize: 12, fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }

  Widget _riskFactorWeightageCard() {
    final palette = context.palette;
    final weights = _riskFactorWeights;
    final keys = weights.keys.toList();

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("CLINICAL FEATURE IMPORTANCE", style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold)),
                    SizedBox(height: 2),
                    Text("Presence frequency in high-risk cases", style: TextStyle(color: palette.secondary, fontSize: 12)),
                  ],
                ),
              ),
              Icon(Icons.assessment_outlined, color: palette.brand, size: 20),
            ],
          ),
          const Divider(height: 24),
          Column(
            children: List.generate(weights.length, (i) {
              final key = keys[i];
              final double pct = (weights[key] ?? 0.0) / 100.0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    SizedBox(
                      width: 100,
                      child: Text(
                        key,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: pct,
                          minHeight: 8,
                          backgroundColor: palette.line.withAlpha((255 * 0.25).round()),
                          valueColor: AlwaysStoppedAnimation(palette.brand),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 44,
                      child: Text(
                        "${(pct * 100).round()}%",
                        textAlign: TextAlign.right,
                        style: TextStyle(color: palette.brand, fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _confidenceHistogramCard() {
    final palette = context.palette;
    final bins = _confidenceBins;
    final keys = bins.keys.toList();
    final maxV = bins.values.reduce(math.max).toDouble().clamp(1.0, 99999.0);

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("CLINICAL AGREEMENT DISTRIBUTION", style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold)),
                    SizedBox(height: 2),
                    Text("Screening counts grouped by model certainty", style: TextStyle(color: palette.secondary, fontSize: 12)),
                  ],
                ),
              ),
              Icon(Icons.analytics_outlined, color: palette.brand, size: 20),
            ],
          ),
          const Divider(height: 24),
          SizedBox(
            height: 120,
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: maxV * 1.2,
                barTouchData: BarTouchData(enabled: false),
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (val, meta) {
                        final idx = val.toInt();
                        if (idx >= 0 && idx < keys.length) {
                          return Text(keys[idx], style: TextStyle(color: palette.secondary, fontSize: 12, fontWeight: FontWeight.bold));
                        }
                        return const SizedBox();
                      },
                    ),
                  ),
                ),
                barGroups: List.generate(bins.length, (i) {
                  final val = bins.values.toList()[i];
                  return BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: val.toDouble(),
                        color: palette.gold,
                        width: 18,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _habitCorrelationCard() {
    final palette = context.palette;
    final data = _habitRiskCorrelation;
    final habits = data['Habits']!;
    final noHabits = data['No Habits']!;
    final maxV = [habits[0] + habits[1], noHabits[0] + noHabits[1]].reduce(math.max).toDouble().clamp(1.0, 99999.0);

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("HABIT RISK CORRELATION", style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold)),
                    SizedBox(height: 2),
                    Text("High vs Low/Int risk based on lifestyle habits", style: TextStyle(color: palette.secondary, fontSize: 12)),
                  ],
                ),
              ),
              Icon(Icons.insights_rounded, color: palette.brand, size: 20),
            ],
          ),
          const Divider(height: 24),
          SizedBox(
            height: 130,
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: maxV * 1.2,
                barTouchData: BarTouchData(enabled: false),
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (val, meta) {
                        if (val == 0) return Padding(padding: EdgeInsets.only(top: 6), child: Text("Has Habits", style: TextStyle(color: palette.secondary, fontSize: 12, fontWeight: FontWeight.bold)));
                        if (val == 1) return Padding(padding: EdgeInsets.only(top: 6), child: Text("No Habits", style: TextStyle(color: palette.secondary, fontSize: 12, fontWeight: FontWeight.bold)));
                        return const SizedBox();
                      },
                    ),
                  ),
                ),
                barGroups: [
                  BarChartGroupData(
                    x: 0,
                    barRods: [
                      BarChartRodData(toY: habits[0].toDouble(), color: palette.high, width: 14, borderRadius: BorderRadius.circular(4)),
                      BarChartRodData(toY: habits[1].toDouble(), color: palette.gold, width: 14, borderRadius: BorderRadius.circular(4)),
                    ],
                  ),
                  BarChartGroupData(
                    x: 1,
                    barRods: [
                      BarChartRodData(toY: noHabits[0].toDouble(), color: palette.high, width: 14, borderRadius: BorderRadius.circular(4)),
                      BarChartRodData(toY: noHabits[1].toDouble(), color: palette.gold, width: 14, borderRadius: BorderRadius.circular(4)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            runSpacing: 6,
            children: [
              _bulletIndicator(palette.high, 'High Risk'),
              const SizedBox(width: 20),
              _bulletIndicator(palette.gold, 'Low/Int Risk'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bulletIndicator(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(color: context.palette.secondary, fontSize: 12, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _topSites() {
    final palette = context.palette;
    final sorted = _sites.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final top = sorted.take(5).toList();
    if (top.isEmpty) return const SizedBox();
    final maxV = top.first.value;

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("ANATOMICAL FREQUENCIES", style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold)),
                    SizedBox(height: 2),
                    Text("Ulcer occurrences by anatomical site", style: TextStyle(color: palette.secondary, fontSize: 12)),
                  ],
                ),
              ),
              Icon(Icons.adjust_rounded, color: palette.brand, size: 20),
            ],
          ),
          const Divider(height: 24),
          Column(
            children: top.map((e) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(e.key, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                        Text('${e.value}', style: TextStyle(color: palette.brand, fontSize: 12, fontWeight: FontWeight.w800)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: e.value / maxV,
                        backgroundColor: palette.action.withAlpha((255 * 0.08).round()),
                        valueColor: AlwaysStoppedAnimation(palette.brand),
                        minHeight: 6,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _actionsCard() {
    final palette = context.palette;
    final actions = _actionsDistribution;
    final total = actions.values.reduce((a, b) => a + b).clamp(1, 99999);

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("RECOMMENDATIONS", style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold)),
                    SizedBox(height: 2),
                    Text("Recorded recommendations by type", style: TextStyle(color: palette.secondary, fontSize: 12)),
                  ],
                ),
              ),
              Icon(Icons.assignment_turned_in_outlined, color: palette.brand, size: 20),
            ],
          ),
          const Divider(height: 24),
          _actionProgressRow('Biopsy Referral', actions['Biopsy Referral']!, total, palette.high),
          const SizedBox(height: 10),
          _actionProgressRow('Follow-up Review', actions['Follow-up']!, total, palette.gold),
          const SizedBox(height: 10),
          _actionProgressRow('Other / unspecified', actions['Other']!, total, palette.low),
        ],
      ),
    );
  }

  Widget _actionProgressRow(String label, int val, int total, Color color) {
    final pct = val / total;
    return Row(
      children: [
        SizedBox(width: 110, child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 8,
              backgroundColor: context.palette.line.withAlpha((255 * 0.25).round()),
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Container(
          width: 52,
          alignment: Alignment.centerRight,
          child: Text("$val (${(pct * 100).round()}%)", style: TextStyle(color: context.palette.secondary, fontSize: 12, fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }

  Widget _savedAuditsTimelineLog() {
    final palette = context.palette;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("AUDIT EXPORTS REGISTRY", style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold)),
                    SizedBox(height: 2),
                    Text("Recent report exports on this device", style: TextStyle(color: palette.secondary, fontSize: 12)),
                  ],
                ),
              ),
              Icon(Icons.history_edu_rounded, color: palette.brand, size: 20),
            ],
          ),
          const Divider(height: 16),
          if (_savedAudits.isEmpty)
            Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  "No audit reports generated yet.",
                  style: TextStyle(color: palette.secondary, fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _savedAudits.length,
              separatorBuilder: (context, index) => const Divider(height: 16),
              itemBuilder: (context, index) {
                final audit = _savedAudits[index];
                final int ts = (audit['timestamp'] as num?)?.toInt() ?? 0;
                final dt = DateTime.fromMillisecondsSinceEpoch(ts);
                final dateStr = "${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}";
                final String range = audit['range']?.toString() ?? 'ALL';
                final int totalCases = (audit['totalCases'] as num?)?.toInt() ?? 0;
                final int high = (audit['highCount'] as num?)?.toInt() ?? 0;
                final agreementVal = (audit['agreement'] as num?)?.toDouble();

                return Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: palette.brand.withAlpha((255 * 0.08).round()),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.picture_as_pdf_rounded, color: palette.brand, size: 18),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Audit Report ($range Filter)",
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            "$dateStr • $totalCases Cases audited",
                            style: TextStyle(color: palette.secondary, fontSize: 9.5),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          "$high High Risk",
                          style: TextStyle(color: palette.warningText, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          agreementVal == null ? "No paired scores" : "Consensus: ${agreementVal.toStringAsFixed(0)}%",
                          style: TextStyle(color: palette.gold, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: context.palette.panel,
      child: child,
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  //  PDF REPORT GENERATION & SIGNATURE BINDING
  // ─────────────────────────────────────────────────────────────────────────────

  pw.Widget _buildPdfSignature() {
    if (_signaturePoints.isEmpty) {
      return pw.Container(
        height: 16,
        alignment: pw.Alignment.center,
        child: pw.Text(
          "NO SIGNATURE SAVED",
          style: pw.TextStyle(fontSize: 5, color: PdfColors.grey, fontWeight: pw.FontWeight.bold),
        ),
      );
    }

    double minX = 99999;
    double maxX = -99999;
    double minY = 99999;
    double maxY = -99999;
    bool hasPoints = false;

    for (final p in _signaturePoints) {
      if (p != null) {
        if (p.dx < minX) minX = p.dx;
        if (p.dx > maxX) maxX = p.dx;
        if (p.dy < minY) minY = p.dy;
        if (p.dy > maxY) maxY = p.dy;
        hasPoints = true;
      }
    }

    if (!hasPoints) {
      return pw.Container(
        height: 16,
        alignment: pw.Alignment.center,
        child: pw.Text(
          "NO SIGNATURE SAVED",
          style: pw.TextStyle(fontSize: 5, color: PdfColors.grey, fontWeight: pw.FontWeight.bold),
        ),
      );
    }

    double width = maxX - minX;
    if (width == 0) width = 1;
    double height = maxY - minY;
    if (height == 0) height = 1;

    double targetWidth = 60.0;
    double targetHeight = 16.0;
    double scale = targetWidth / width;
    if (targetHeight / height < scale) {
      scale = targetHeight / height;
    }
    if (scale > 2.0) scale = 2.0;

    return pw.CustomPaint(
      size: const PdfPoint(60.0, 16.0),
      painter: (canvas, size) {
        canvas.setStrokeColor(const PdfColor.fromInt(0xFF7B1E3A));
        canvas.setLineWidth(1.0);
        canvas.setLineCap(PdfLineCap.round);
        
        bool isNewStroke = true;
        PdfPoint lastPoint = const PdfPoint(0, 0);
        
        for (final p in _signaturePoints) {
          if (p == null) {
            isNewStroke = true;
          } else {
            double scaledX = (p.dx - minX) * scale;
            double scaledY = size.y - ((p.dy - minY) * scale);
            
            PdfPoint currentPoint = PdfPoint(scaledX, scaledY);
            if (!isNewStroke) {
              canvas.moveTo(lastPoint.x, lastPoint.y);
              canvas.lineTo(currentPoint.x, currentPoint.y);
              canvas.strokePath();
            }
            lastPoint = currentPoint;
            isNewStroke = false;
          }
        }
      },
    );
  }

  Future<void> _exportPdfReport() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final docName = Session.instance.displayName.toUpperCase();
      final license = _licenseNo;
      final totalCasesCount = _total;
      final highCount = _riskCount('HIGH');
      final medCount = _riskCount('INTERMEDIATE');
      final lowCount = _riskCount('LOW');
      final agreement = _agreementRate;

      final sitesList = _sites.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

      final entry = {
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'range': _selectedRange,
        'totalCases': totalCasesCount,
        'highCount': highCount,
        'agreement': agreement,
      };
      final pdfDoc = await createCaseReport();

      pdfDoc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          build: (pw.Context context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // Header
                pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: const pw.BoxDecoration(
                    color: PdfColor.fromInt(0xFF7B1E3A),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            "SAVEETHA DENTAL COLLEGE & HOSPITAL",
                            style: pw.TextStyle(color: const PdfColor.fromInt(0xFFF9D99F), fontSize: 10, fontWeight: pw.FontWeight.bold),
                          ),
                          pw.SizedBox(height: 2),
                          pw.Text(
                            "CLINICAL INSIGHTS & CASELOAD AUDIT REPORT",
                            style: pw.TextStyle(color: PdfColors.white, fontSize: 13, fontWeight: pw.FontWeight.bold),
                          ),
                        ],
                      ),
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.end,
                        children: [
                          pw.Text("Generated on:", style: const pw.TextStyle(color: PdfColors.grey300, fontSize: 8)),
                          pw.Text(
                            "${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}",
                            style: pw.TextStyle(color: PdfColors.white, fontSize: 9, fontWeight: pw.FontWeight.bold),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 20),

                // Clinician Professional Details
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text("CHIEF INVESTIGATOR / CLINICIAN", style: pw.TextStyle(fontSize: 8, color: PdfColors.grey)),
                        pw.Text("DR. $docName", style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text("DENTAL COUNCIL LICENSE NO.", style: pw.TextStyle(fontSize: 8, color: PdfColors.grey)),
                        pw.Text(license, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
                pw.SizedBox(height: 10),
                pw.Container(height: 1, color: const PdfColor.fromInt(0xFFE8DDD8)),
                pw.SizedBox(height: 16),

                // Summary Stats
                pw.Text("CASELOAD PERFORMANCE SUMMARY", style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF7B1E3A))),
                pw.SizedBox(height: 10),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                  children: [
                    _pdfStatBox("Total Screenings", totalCasesCount.toString()),
                    _pdfStatBox("High Risk Cases", highCount.toString()),
                    _pdfStatBox("Int. Risk Cases", medCount.toString()),
                    _pdfStatBox("Low Risk Cases", lowCount.toString()),
                    _pdfStatBox("Consensus Rate", agreement == null ? "N/A" : "${agreement.toStringAsFixed(0)}%"),
                  ],
                ),
                pw.SizedBox(height: 20),

                // Sites Table
                pw.Text("TOP ANATOMICAL SITES DISTRIBUTION", style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF7B1E3A))),
                pw.SizedBox(height: 10),
                pw.TableHelper.fromTextArray(
                  border: pw.TableBorder.all(color: const PdfColor.fromInt(0xFFE8DDD8), width: 0.5),
                  headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold),
                  headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF7B1E3A)),
                  headers: ['Anatomical Site Location', 'Cases Count', 'Percentage'],
                  data: sitesList.isEmpty
                      ? [['No cases', '0', '0%']]
                      : sitesList.map((e) {
                          final pct = ((e.value / totalCasesCount.clamp(1, 99999)) * 100).round();
                          return [e.key, e.value.toString(), '$pct%'];
                        }).toList(),
                ),
                pw.Spacer(),

                // Sign-off
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text("AUDITING SYSTEM STAMP", style: pw.TextStyle(fontSize: 7, color: PdfColors.grey)),
                        pw.Text("Saveetha Oral Sentry", style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFFC9A84C))),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.center,
                      children: [
                        _buildPdfSignature(),
                        pw.Container(width: 80, height: 0.5, color: const PdfColor.fromInt(0xFF9E8A8F)),
                        pw.SizedBox(height: 3),
                        pw.Text("AUTHORIZED CLINICIAN SIGNATURE", style: pw.TextStyle(fontSize: 7, color: PdfColors.grey)),
                      ],
                    ),
                  ],
                ),
                pw.SizedBox(height: 12),
                pw.Container(height: 1, color: const PdfColor.fromInt(0xFF7B1E3A)),
                pw.SizedBox(height: 4),
                pw.Text("This report summarizes the screening records available at export.", style: pw.TextStyle(fontSize: 6, color: PdfColors.grey)),
              ],
            );
          },
        ),
      );

      final printed = await Printing.layoutPdf(
        onLayout: (format) async => pdfDoc.save(),
        name: 'SDC_Clinical_Audit_${DateTime.now().millisecondsSinceEpoch}.pdf',
      );
      if (printed && mounted) await _saveAuditLogEntry(entry);
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Failed to generate PDF Report: $e')),
      );
    }
  }

  pw.Widget _pdfStatBox(String label, String val) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: const PdfColor.fromInt(0xFFE8DDD8)),
        color: const PdfColor.fromInt(0xFFFAF7F4),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
      ),
      alignment: pw.Alignment.center,
      child: pw.Column(
        children: [
          pw.Text(val, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF7B1E3A))),
          pw.SizedBox(height: 2),
          pw.Text(label, style: const pw.TextStyle(fontSize: 7, color: PdfColors.black)),
        ],
      ),
    );
  }
}
