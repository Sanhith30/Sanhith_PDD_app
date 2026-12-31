import 'dart:math' as math;
import '../dashboard_panels.dart';
import '../design.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../db/local_db.dart';
import '../db/session.dart';

class WebDashboardPage extends StatefulWidget {
  const WebDashboardPage({super.key});

  @override
  State<WebDashboardPage> createState() => _WebDashboardPageState();
}

class _WebDashboardPageState extends State<WebDashboardPage> {
  PatientOverview? _overview;
  bool _loadFailed = false;
  int _loadId = 0;
  PatientFilter _riskFilter = PatientFilter.all;

  List<Map<String, dynamic>> _activeNotifications = [];

  @override
  void initState() {
    super.initState();
    _loadCases();
  }

  Future<void> _loadCases() async {
    final id = ++_loadId;
    if (_loadFailed && mounted) setState(() => _loadFailed = false);
    final prefs = await SharedPreferences.getInstance();
    final List<Map<String, dynamic>> cases;
    try {
      cases = await LocalDb.instance.getCases(
        Session.instance.doctorId,
        reportFailure: true,
      );
    } on FormatException {
      if (mounted && id == _loadId) {
        setState(() => _loadFailed = true);
      }
      return;
    }
    if (!mounted || id != _loadId) return;
    final dismissedList =
        prefs.getStringList('pref_dismissed_notifications') ?? [];

    final overview = PatientOverview(cases);
    // Notifications
    final List<Map<String, dynamic>> notifications = [];
    for (final c in overview.patients) {
      final risk = (c['risk_category'] ?? '').toString();
      final caseId = c['id']?.toString() ?? '';
      final patientName = c['patient_name'] ?? 'Anonymous';
      final key = 'high_risk_$caseId';

      if (risk.toUpperCase().contains('HIGH') && !dismissedList.contains(key)) {
        notifications.add({
          'key': key,
          'body': 'Review the assessment for $patientName.',
          'caseId': c['id'],
        });
      }
    }

    if (mounted) {
      setState(() {
        _overview = overview;
        _activeNotifications = notifications;
      });
    }
  }

  Future<void> _dismissNotification(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('pref_dismissed_notifications') ?? [];
    list.add(key);
    await prefs.setStringList('pref_dismissed_notifications', list);
    if (!mounted) return;
    setState(() {
      _activeNotifications.removeWhere((item) => item['key'] == key);
    });
  }

  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _open(String route, {Object? arguments}) async {
    await Navigator.pushNamed(context, route, arguments: arguments);
    if (mounted) await _loadCases();
  }

  void _clear() {
    _search.clear();
    setState(() => _riskFilter = PatientFilter.all);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final query = _search.text.trim().toLowerCase();
    final filteredPatients =
        _overview?.patients.where((c) {
          if (!_riskFilter.includes(c)) return false;
          return query.isEmpty ||
              (c['patient_name'] ?? '').toString().toLowerCase().contains(
                query,
              ) ||
              (c['patient_id'] ?? '').toString().toLowerCase().contains(query);
        }).toList() ??
        [];
    final filtered = query.isNotEmpty || _riskFilter != PatientFilter.all;
    final window = MediaQuery.sizeOf(context);
    final sidebar = window.width >= 1140 && window.height >= 560;
    return LayoutBuilder(
      builder: (context, size) {
        final compact = size.maxWidth < 720;
        final inset = math.max(
          compact ? 16.0 : 32.0,
          (size.maxWidth - 1240) / 2,
        );
        final searchBar = TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'Search by name or patient ID',
            labelStyle: TextStyle(fontSize: 14, color: palette.secondary),
            fillColor: palette.surface,
            filled: true,
            prefixIcon: const Icon(Icons.search, size: 21),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    onPressed: () => setState(_search.clear),
                    icon: const Icon(Icons.close_rounded),
                  ),
            enabledBorder: OutlineInputBorder(
              borderRadius: Sentry.radius,
              borderSide: BorderSide(color: palette.line),
            ),
            border: const OutlineInputBorder(borderRadius: Sentry.radius),
          ),
        );
        final heading = DashboardListHeading(
          title: 'Patient overview',
          filter: _riskFilter,
          clear: () => setState(() => _riskFilter = PatientFilter.all),
          action: compact ? null : SizedBox(width: 330, child: searchBar),
        );
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(inset, compact ? 22 : 32, inset, 16),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              sidebar ? 'Dashboard' : 'Saveetha Oral Sentry',
                              style: TextStyle(
                                fontSize: sidebar ? 28 : 22,
                                fontWeight: FontWeight.w700,
                                color: sidebar ? palette.ink : palette.brand,
                                letterSpacing: -.65,
                              ),
                            ),
                          ),
                        ),
                        if (sidebar) ...[
                          Icon(
                            Icons.calendar_today_outlined,
                            size: 16,
                            color: palette.secondary,
                          ),
                          const SizedBox(width: 9),
                          Text(
                            MaterialLocalizations.of(
                              context,
                            ).formatMediumDate(DateTime.now()),
                            style: TextStyle(
                              color: palette.secondary,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(width: 12),
                        ],
                        IconButton(
                          tooltip: 'Refresh dashboard',
                          onPressed: _loadCases,
                          icon: const Icon(Icons.refresh_rounded, size: 22),
                          color: palette.secondary,
                        ),
                        const SizedBox(width: 10),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: palette.gold.withValues(alpha: .65),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: SizedBox.square(
                              dimension: 36,
                              child: ClipOval(
                                child: DashboardInitials(
                                  Session.instance.displayName,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      clinicianGreeting(Session.instance.displayName),
                      style: TextStyle(fontSize: 15, color: palette.secondary),
                    ),
                    SizedBox(height: compact ? 16 : 24),
                    if (!_loadFailed)
                      DashboardPanels(
                        overview: _overview,
                        selected: _riskFilter,
                        onFilter: (filter) =>
                            setState(() => _riskFilter = filter),
                        onNewCase: () => _open('/new_case'),
                      ),
                    const SizedBox(height: 24),
                    if (!_loadFailed && _activeNotifications.isNotEmpty)
                      _buildAlerts(),
                    heading,
                    if (compact) ...[const SizedBox(height: 14), searchBar],
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(inset, 0, inset, 28),
              sliver: DecoratedSliver(
                decoration: palette.panel,
                sliver: _loadFailed
                    ? SliverToBoxAdapter(
                        child: DashboardRetry(retry: _loadCases),
                      )
                    : _overview == null
                    ? SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.all(30),
                          child: Center(
                            child: EqualizerBars(
                              color: palette.brand,
                              semanticsLabel: 'Loading patients',
                            ),
                          ),
                        ),
                      )
                    : filteredPatients.isEmpty
                    ? SliverToBoxAdapter(
                        child: DashboardEmpty(
                          filtered: filtered,
                          clear: _clear,
                        ),
                      )
                    : SliverList.separated(
                        itemCount: filteredPatients.length,
                        separatorBuilder: (_, i) => Divider(
                          height: 1,
                          indent: 18,
                          endIndent: 18,
                          color: palette.line,
                        ),
                        itemBuilder: (rowContext, i) => PressSurface(
                          scale: .994,
                          lift: 1,
                          child: _buildPatientRow(
                            rowContext,
                            filteredPatients[i],
                            compact,
                          ),
                        ),
                      ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildAlerts() {
    final palette = context.palette;
    final count = _activeNotifications.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Material(
        color: palette.tone(const Color(0xFFFDEEEE), palette.highSurface),
        shape: RoundedRectangleBorder(
          borderRadius: Sentry.radius,
          side: BorderSide(
            color: palette.tone(const Color(0xFFF5D6D6), palette.highSurface),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          key: const PageStorageKey('dashboard-alerts'),
          shape: const Border(),
          collapsedShape: const Border(),
          initiallyExpanded: count == 1,
          leading: Icon(
            Icons.notifications_active_outlined,
            size: 21,
            color: palette.high,
          ),
          title: Text(
            count == 1 ? '1 high-risk alert' : '$count high-risk alerts',
            style: TextStyle(
              fontSize: 15,
              color: palette.high,
              fontWeight: FontWeight.w600,
            ),
          ),
          children: [
            for (final n in _activeNotifications)
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      style: TextButton.styleFrom(
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                      ),
                      onPressed: () =>
                          _open('/case_detail', arguments: n['caseId']),
                      child: Text(n['body'] as String),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Dismiss alert',
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => _dismissNotification(n['key'] as String),
                  ),
                  const SizedBox(width: 6),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPatientRow(
    BuildContext rowContext,
    Map<String, dynamic> patient,
    bool compact,
  ) {
    final palette = context.palette;
    final name = patient['patient_name']?.toString() ?? 'Unknown patient';
    final risk = patient['risk_category']?.toString() ?? 'Pending';
    final score = double.tryParse(patient['risk_score']?.toString() ?? '');
    final photo = patient['patient_photo']?.toString() ?? '';
    final showScore = patient['status'] == 'Completed' && score != null;
    final status = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 14,
      runSpacing: 4,
      children: [
        RiskLabel(risk),
        if (showScore)
          Text(
            '${score.toStringAsFixed(1)}%',
            style: TextStyle(
              fontSize: 15,
              fontFeatures: [FontFeature.tabularFigures()],
              color: palette.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
    final stackStatus =
        compact || MediaQuery.textScalerOf(context).scale(1) > 1.2;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: Sentry.radius,
        hoverColor: palette.brand.withValues(alpha: .045),
        onTap: () => _open(
          '/case_detail',
          arguments: CaseOpening.fromRow(rowContext, patient['id'] as int),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 14 : 22,
            vertical: compact ? 14 : 19,
          ),
          child: Row(
            children: [
              SizedBox.square(
                dimension: compact ? 38 : 44,
                child: ClipOval(
                  child: photo.isEmpty
                      ? DashboardInitials(name)
                      : Image.network(
                          LocalDb.resolveUrl(photo),
                          fit: BoxFit.cover,
                          loadingBuilder: (context, child, progress) =>
                              progress == null
                              ? child
                              : const Center(
                                  child: EqualizerBars(
                                    width: 20,
                                    semanticsLabel: 'Loading photo',
                                  ),
                                ),
                          errorBuilder: (_, error, stackTrace) =>
                              DashboardInitials(name),
                        ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        color: palette.ink,
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Patient ID: ${patient['patient_id']}',
                      style: TextStyle(color: palette.secondary, fontSize: 13),
                    ),
                    if (stackStatus) ...[const SizedBox(height: 8), status],
                  ],
                ),
              ),
              if (!stackStatus) ...[
                if (patient['created_at'] is int)
                  Expanded(
                    child: Text(
                      MaterialLocalizations.of(context).formatShortDate(
                        DateTime.fromMillisecondsSinceEpoch(
                          patient['created_at'] as int,
                        ),
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: palette.secondary, fontSize: 14),
                    ),
                  ),
                Expanded(
                  child: Align(alignment: Alignment.centerRight, child: status),
                ),
              ],
              SizedBox(width: compact ? 4 : 22),
              Icon(
                Icons.chevron_right_rounded,
                color: palette.secondary,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
