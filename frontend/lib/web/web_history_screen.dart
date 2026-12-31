import '../design.dart';
import 'clinical_switch.dart';
import 'package:flutter/material.dart';
import '../db/local_db.dart';
import '../db/session.dart';

class WebHistoryScreen extends StatefulWidget {
  const WebHistoryScreen({super.key});

  @override
  State<WebHistoryScreen> createState() => _WebHistoryScreenState();
}

class _WebHistoryScreenState extends State<WebHistoryScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _filterRisk = 'ALL';
  bool _deduplicate = true;
  DateTimeRange? _selectedDateRange;

  List<Map<String, dynamic>> _allCases = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadCases();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCases() async {
    setState(() => _loading = true);
    try {
      final cases = await LocalDb.instance.getCases(Session.instance.doctorId);
      List<Map<String, dynamic>> processedCases = cases;

      if (_deduplicate) {
        final Map<String, Map<String, dynamic>> uniqueMap = {};
        for (var c in cases) {
          final pid = c['patient_id']?.toString() ?? 'unknown';
          if (!uniqueMap.containsKey(pid)) {
            uniqueMap[pid] = c;
          }
        }
        processedCases = uniqueMap.values.toList();
      }

      if (mounted) {
        setState(() {
          _allCases = processedCases;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _selectDateRange() async {
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      initialDateRange: _selectedDateRange,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      builder: (context, child) {
        if (context.palette.isDark) return child!;
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Sentry.brand,
              onPrimary: Colors.white,
              surface: Sentry.paper,
              onSurface: Sentry.ink,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _selectedDateRange = picked;
      });
      _loadCases();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    if (_loading) {
      return Center(
        child: EqualizerBars(
          color: palette.brand,
          semanticsLabel: 'Loading case history',
        ),
      );
    }

    final filtered = _allCases.where((c) {
      final name = (c['patient_name'] ?? '').toString().toLowerCase();
      final pid = (c['patient_id'] ?? '').toString().toLowerCase();
      final matchesSearch =
          name.contains(_searchQuery.toLowerCase()) ||
          pid.contains(_searchQuery.toLowerCase());

      if (_filterRisk != 'ALL') {
        final cat = (c['risk_category'] ?? '').toString().toUpperCase();
        if (_filterRisk == 'HIGH' && !cat.contains('HIGH')) return false;
        if (_filterRisk == 'INTERMEDIATE' &&
            !cat.contains('INTERMEDIATE') &&
            !cat.contains('MODERATE')) {
          return false;
        }
        if (_filterRisk == 'LOW' && !cat.contains('LOW')) return false;
      }

      if (_selectedDateRange != null) {
        final timestampMs = c['created_at'] as int? ?? 0;
        final date = DateTime.fromMillisecondsSinceEpoch(timestampMs);
        if (date.isBefore(_selectedDateRange!.start) ||
            date.isAfter(
              _selectedDateRange!.end.add(const Duration(days: 1)),
            )) {
          return false;
        }
      }

      return matchesSearch;
    }).toList();

    return LayoutBuilder(
      builder: (context, box) {
        final wide =
            box.maxWidth >= 940 &&
            MediaQuery.textScalerOf(context).scale(1) <= 1.25;
        final date = _selectedDateRange;
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                wide ? 32 : 16,
                wide ? 32 : 16,
                wide ? 32 : 16,
                18,
              ),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('Case history', style: palette.header),
                        TextButton.icon(
                          icon: const Icon(Icons.refresh),
                          label: const Text('Reset filters'),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() {
                              _searchQuery = '';
                              _selectedDateRange = null;
                              _filterRisk = 'ALL';
                              _deduplicate = true;
                            });
                            _loadCases();
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: _searchCtrl,
                      onChanged: (value) =>
                          setState(() => _searchQuery = value),
                      decoration: InputDecoration(
                        labelText: 'Search by name or patient ID',
                        prefixIcon: Icon(Icons.search),
                        border: palette.outline,
                        enabledBorder: palette.outline,
                        filled: true,
                        fillColor: palette.surface,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 20,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        MergeSemantics(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Flexible(
                                child: Text('Latest case per patient'),
                              ),
                              clinicalSwitch(
                                context,
                                value: _deduplicate,
                                tint: palette.brand,
                                onChanged: (val) {
                                  setState(() => _deduplicate = val);
                                  _loadCases();
                                },
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: _selectDateRange,
                          icon: const Icon(Icons.date_range),
                          label: Text(
                            date == null
                                ? 'Filter by date'
                                : '${date.start.toString().split(" ")[0]} – ${date.end.toString().split(" ")[0]}',
                          ),
                        ),
                        DropdownButton<String>(
                          value: _filterRisk,
                          onChanged: (v) {
                            if (v != null) setState(() => _filterRisk = v);
                          },
                          items: [
                            for (final value in [
                              'All risks',
                              'High',
                              'Intermediate',
                              'Low',
                            ])
                              DropdownMenuItem(
                                value: value.split(' ').first.toUpperCase(),
                                child: Text(value),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  wide ? 32 : 16,
                  0,
                  wide ? 32 : 16,
                  14,
                ),
                child: Text(
                  '${filtered.length} ${_deduplicate ? (filtered.length == 1 ? 'patient' : 'patients') : (filtered.length == 1 ? 'visit' : 'visits')}',
                  style: palette.section,
                ),
              ),
            ),
            if (filtered.isEmpty)
              SliverToBoxAdapter(child: _buildEmptyState())
            else ...[
              if (wide)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(48, 0, 48, 12),
                    child: Row(
                      children: [
                        Expanded(flex: 3, child: Text('Patient')),
                        Expanded(flex: 2, child: Text('Patient ID')),
                        Expanded(flex: 2, child: Text('Age / sex')),
                        Expanded(flex: 2, child: Text('Risk')),
                        Expanded(flex: 2, child: Text('Score')),
                        Expanded(flex: 2, child: Text('Date')),
                        Spacer(),
                      ],
                    ),
                  ),
                ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  wide ? 24 : 12,
                  0,
                  wide ? 24 : 12,
                  24,
                ),
                sliver: SliverList.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, i) =>
                      Divider(height: 1, color: palette.line),
                  itemBuilder: (context, i) {
                    final c = filtered[i];
                    return PressSurface(
                      child: Material(
                        color: palette.surface,
                        clipBehavior: Clip.antiAlias,
                        borderRadius: BorderRadius.vertical(
                          top: i == 0 ? const Radius.circular(18) : Radius.zero,
                          bottom: i == filtered.length - 1
                              ? const Radius.circular(18)
                              : Radius.zero,
                        ),
                        child: wide
                            ? _buildPatientRow(context, c)
                            : ListTile(
                                title: Text(
                                  c['patient_name'] ?? 'Unknown patient',
                                ),
                                subtitle: Text(
                                  "ID ${c['patient_id']} · ${c['patient_age'] ?? 'N/A'} / ${c['patient_sex'] ?? 'N/A'}\n"
                                  "${c['risk_category'] ?? 'Pending'} · ${DateTime.fromMillisecondsSinceEpoch(c['created_at'] as int).toString().split(' ')[0]}"
                                  "${c['status'] == 'Completed' ? ' · ${c['risk_score']}%' : ''}",
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => Navigator.pushNamed(
                                  context,
                                  '/case_detail',
                                  arguments: CaseOpening.fromRow(
                                    context,
                                    c['id'] as int,
                                  ),
                                ),
                              ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildPatientRow(BuildContext rowContext, Map<String, dynamic> c) {
    final palette = context.palette;
    final riskCategory = (c['risk_category'] ?? 'Pending').toString();
    final double riskScore =
        double.tryParse(c['risk_score']?.toString() ?? '') ?? 0.0;

    Color riskColor = palette.secondary;
    if (riskCategory.toUpperCase().contains('HIGH')) {
      riskColor = palette.high;
    } else if (riskCategory.toUpperCase().contains('INTERMEDIATE') ||
        riskCategory.toUpperCase().contains('MODERATE')) {
      riskColor = palette.intermediate;
    } else if (riskCategory.toUpperCase().contains('LOW')) {
      riskColor = palette.low;
    }

    final timestampMs = c['created_at'] as int? ?? 0;
    final dateStr = DateTime.fromMillisecondsSinceEpoch(
      timestampMs,
    ).toLocal().toString().split(" ")[0];

    return InkWell(
      onTap: () {
        Navigator.pushNamed(
          context,
          '/case_detail',
          arguments: CaseOpening.fromRow(rowContext, c['id'] as int),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Row(
          children: [
            // Patient details (Photo & Name)
            Expanded(
              flex: 3,
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: palette.paper,
                      shape: BoxShape.circle,
                      image:
                          c['patient_photo'] != null &&
                              c['patient_photo'].toString().isNotEmpty
                          ? DecorationImage(
                              image: NetworkImage(
                                LocalDb.resolveUrl(
                                  c['patient_photo'].toString(),
                                ),
                              ),
                              fit: BoxFit.cover,
                            )
                          : null,
                    ),
                    child:
                        c['patient_photo'] == null ||
                            c['patient_photo'].toString().isEmpty
                        ? Icon(
                            Icons.person_rounded,
                            color: palette.secondary,
                            size: 18,
                          )
                        : null,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      c['patient_name'] ?? 'Anonymous',
                      style: TextStyle(
                        color: palette.ink,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Patient ID
            Expanded(
              flex: 2,
              child: Text(
                c['patient_id'] ?? 'N/A',
                style: TextStyle(color: palette.ink, fontSize: 13.5),
              ),
            ),
            // Age / Sex
            Expanded(
              flex: 2,
              child: Text(
                '${c['patient_age'] ?? "N/A"} / ${c['patient_sex'] ?? "N/A"}',
                style: TextStyle(color: palette.ink, fontSize: 13.5),
              ),
            ),
            // Risk Category
            Expanded(
              flex: 2,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: riskColor.withAlpha((255 * 0.08).round()),
                    borderRadius: Sentry.radius,
                  ),
                  child: Text(
                    riskCategory,
                    style: TextStyle(
                      color: riskColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ),
            // Risk Score
            Expanded(
              flex: 2,
              child: Text(
                '${riskScore.toStringAsFixed(1)}%',
                style: TextStyle(
                  color: palette.ink,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
            // Date
            Expanded(
              flex: 2,
              child: Text(
                dateStr,
                style: TextStyle(color: palette.secondary, fontSize: 13.5),
              ),
            ),
            // Action
            Expanded(
              flex: 1,
              child: Align(
                alignment: Alignment.centerRight,
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: palette.secondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final palette = context.palette;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: palette.tone(const Color(0xFFF7F3F0), palette.field),
            ),
            child: Icon(
              Icons.search_off_rounded,
              size: 36,
              color: palette.secondary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No records match your query',
            style: TextStyle(
              color: palette.ink,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Try another patient ID or clear the filters.',
            style: TextStyle(color: palette.secondary, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
