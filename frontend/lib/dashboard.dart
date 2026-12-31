import 'dashboard_panels.dart';
import 'design.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'dart:io';
import 'db/local_db.dart';
import 'db/session.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key, this.onHistory});
  final VoidCallback? onHistory;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  PatientOverview? _overview;
  bool _loadFailed = false;
  int _loadId = 0;
  PatientFilter _filter = PatientFilter.all;

  bool _compactView = false;
  List<String> _dismissedNotifications = [];
  List<Map<String, dynamic>> _activeNotifications = [];

  @override
  void initState() {
    super.initState();
    _loadCases();
  }

  Future<void> _loadCases() async {
    final id = ++_loadId;
    if (_loadFailed && mounted) setState(() => _loadFailed = false);
    if (!mounted) return;
    final prefs = await SharedPreferences.getInstance();
    final compact = prefs.getBool('pref_compact_view') ?? false;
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

    // Load dismissed notifications list
    final dismissedList =
        prefs.getStringList('pref_dismissed_notifications') ?? [];

    final overview = PatientOverview(cases);
    // Dynamically generate clinician notifications
    final List<Map<String, dynamic>> notifications = [];

    // 1. High Risk Case Alerts
    for (final c in overview.patients) {
      final risk = (c['risk_category'] ?? '').toString();
      final caseId = c['id']?.toString() ?? '';
      final patientName = c['patient_name'] ?? 'Anonymous';
      final key = 'high_risk_$caseId';

      if (risk.toUpperCase().contains('HIGH') && !dismissedList.contains(key)) {
        notifications.add({
          'key': key,
          'type': 'high_risk',
          'title': 'High risk',
          'body': 'Review the assessment for $patientName.',
          'icon': Icons.warning_rounded,
          'caseId': c['id'],
        });
      }
    }

    if (mounted) {
      setState(() {
        _compactView = compact;
        _overview = overview;
        _dismissedNotifications = dismissedList;
        _activeNotifications = notifications;
      });
    }
  }

  Future<void> _dismissNotification(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final list = List<String>.from(_dismissedNotifications);
    if (!list.contains(key)) {
      list.add(key);
    }
    await prefs.setStringList('pref_dismissed_notifications', list);
    if (mounted) {
      setState(() {
        _dismissedNotifications = list;
        _activeNotifications.removeWhere((item) => item['key'] == key);
      });
    }
  }

  void _showNotificationsBottomSheet() {
    showModalBottomSheet(
      context: context,
      sheetAnimationStyle: SentryMotion.sheet(context),
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              height: MediaQuery.of(context).size.height * 0.6,
              decoration: BoxDecoration(
                color: context.palette.paper,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(24),
                  topRight: Radius.circular(24),
                ),
              ),
              child: Column(
                children: [
                  // Header
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    decoration: BoxDecoration(
                      color: context.palette.action,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(24),
                        topRight: Radius.circular(24),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.notifications_rounded,
                              color: context.palette.gold,
                              size: 20,
                            ),
                            SizedBox(width: 10),
                            Text(
                              "CLINICAL ALERTS",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ],
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(
                            Icons.close,
                            color: Colors.white70,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Body
                  Expanded(
                    child: _activeNotifications.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.notifications_off_rounded,
                                  color: context.palette.secondary.withAlpha(
                                    (255 * 0.3).round(),
                                  ),
                                  size: 48,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  "No active notifications",
                                  style: TextStyle(
                                    color: context.palette.secondary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            itemCount: _activeNotifications.length,
                            separatorBuilder: (context, index) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final item = _activeNotifications[index];
                              return Dismissible(
                                key: Key(item['key']),
                                background: Container(
                                  color: Colors.red,
                                  alignment: Alignment.centerRight,
                                  padding: const EdgeInsets.only(right: 20),
                                  child: const Icon(
                                    Icons.delete_sweep_rounded,
                                    color: Colors.white,
                                  ),
                                ),
                                direction: DismissDirection.endToStart,
                                onDismissed: (direction) async {
                                  final String key = item['key'];
                                  await _dismissNotification(key);
                                  setModalState(() {});
                                },
                                child: ListTile(
                                  leading: Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: context.palette
                                          .tone(
                                            Colors.red,
                                            context.palette.high,
                                          )
                                          .withAlpha((255 * 0.1).round()),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      item['icon'] as IconData,
                                      color: context.palette.tone(
                                        Colors.red,
                                        context.palette.high,
                                      ),
                                      size: 20,
                                    ),
                                  ),
                                  title: Text(
                                    item['title'] as String,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: context.palette.ink,
                                    ),
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      item['body'] as String,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: context.palette.secondary,
                                        height: 1.3,
                                      ),
                                    ),
                                  ),
                                  trailing: Icon(
                                    Icons.arrow_forward_ios_rounded,
                                    size: 12,
                                    color: context.palette.secondary,
                                  ),
                                  onTap: () {
                                    Navigator.pop(
                                      context,
                                    ); // Close bottom sheet
                                    if (item['type'] == 'high_risk') {
                                      Navigator.pushNamed(
                                        context,
                                        '/case_detail',
                                        arguments: item['caseId'],
                                      ).then((_) {
                                        _loadCases();
                                      });
                                    }
                                  },
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final patients =
        _overview?.patients.where(_filter.includes).take(5).toList() ?? [];
    return Scaffold(
      backgroundColor: palette.paper,
      body: EqualizerRefresh(
        onRefresh: _loadCases,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            _buildAppBar(),
            SliverToBoxAdapter(
              child: Center(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 1160),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!_loadFailed)
                        DashboardPanels(
                          overview: _overview,
                          selected: _filter,
                          onFilter: (filter) =>
                              setState(() => _filter = filter),
                          onNewCase: () => _open('/new_case'),
                        ),
                      const SizedBox(height: 18),
                      DashboardListHeading(
                        title: 'Recent assessments',
                        filter: _filter,
                        clear: _clearFilter,
                        action: TextButton(
                          onPressed:
                              widget.onHistory ?? () => _open('/history'),
                          child: const Text(
                            'View all',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      DecoratedBox(
                        decoration: palette.panel,
                        child: Material(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(22),
                          clipBehavior: Clip.antiAlias,
                          child: _loadFailed
                              ? DashboardRetry(retry: _loadCases)
                              : _overview == null
                              ? const Padding(
                                  padding: EdgeInsets.all(24),
                                  child: Center(
                                    child: EqualizerBars(
                                      semanticsLabel: 'Loading assessments',
                                    ),
                                  ),
                                )
                              : patients.isEmpty
                              ? DashboardEmpty(
                                  filtered: _filter != PatientFilter.all,
                                  clear: _clearFilter,
                                )
                              : Column(
                                  children: [
                                    for (final (index, patient)
                                        in patients.indexed) ...[
                                      if (index > 0)
                                        Divider(
                                          height: 1,
                                          indent: 16,
                                          endIndent: 16,
                                          color: palette.line,
                                        ),
                                      Builder(
                                        builder: (rowContext) => PressSurface(
                                          scale: .99,
                                          lift: 1,
                                          child: _buildRecentCard(
                                            rowContext,
                                            patient,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _clearFilter() => setState(() => _filter = PatientFilter.all);

  Future<void> _open(String route, {Object? arguments}) async {
    await Navigator.pushNamed(context, route, arguments: arguments);
    if (mounted) await _loadCases();
  }

  Widget _buildAppBar() => SliverAppBar(
    pinned: true,
    automaticallyImplyLeading: false,
    backgroundColor: context.palette.paper,
    surfaceTintColor: Colors.transparent,
    foregroundColor: context.palette.brand,
    toolbarHeight: 84,
    titleSpacing: 20,
    title: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'Saveetha Oral Sentry',
            style: TextStyle(
              fontSize: 20,
              color: context.palette.brand,
              fontWeight: FontWeight.w700,
              letterSpacing: -.6,
            ),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          clinicianGreeting(Session.instance.displayName),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 14,
            color: context.palette.secondary,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    ),
    actions: [
      IconButton(
        tooltip: 'Notifications',
        onPressed: _showNotificationsBottomSheet,
        icon: Badge.count(
          count: _activeNotifications.length,
          isLabelVisible: _activeNotifications.isNotEmpty,
          child: const Icon(Icons.notifications_outlined),
        ),
      ),
      IconButton(
        tooltip: 'Profile',
        onPressed: () => _open('/profile'),
        icon: SizedBox.square(
          dimension: 40,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: Sentry.champagne,
              shape: BoxShape.circle,
            ),
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: ClipOval(child: _buildDoctorAvatar()),
            ),
          ),
        ),
      ),
      const SizedBox(width: 10),
    ],
  );

  Widget _buildRecentCard(BuildContext rowContext, Map<String, dynamic> c) {
    final name = c['patient_name']?.toString() ?? 'Anonymous';
    final risk = c['risk_category']?.toString() ?? 'Pending';
    final clinician = c['doctor_name']?.toString() ?? 'Unknown';
    return InkWell(
      onTap: () {
        SentryMotion.select(rowContext);
        _open(
          '/case_detail',
          arguments: CaseOpening.fromRow(rowContext, c['id'] as int),
        );
      },
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 16,
          vertical: _compactView ? 10 : 16,
        ),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 40,
              child: ClipOval(
                child: _buildPatientAvatar(c['patient_photo'], name),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AssessmentSummary(
                name: name,
                patientId: '${c['patient_id']}',
                clinician: clinician,
                risk: risk,
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right_rounded,
              color: context.palette.secondary,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPatientAvatar(String? photo, String name) {
    if (photo == null || photo.isEmpty) {
      return DashboardInitials(name);
    }
    if (photo.startsWith('/static') || photo.startsWith('http')) {
      final String fullUrl = photo.startsWith('http')
          ? photo
          : '${LocalDb.baseUrl}$photo';
      return Image.network(
        fullUrl,
        headers: const {'Bypass-Tunnel-Reminder': 'true'},
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => DashboardInitials(name),
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Center(
            child: SizedBox(
              width: 14,
              height: 14,
              child: EqualizerBars(
                color: context.palette.brand,
                semanticsLabel: 'Loading photo',
              ),
            ),
          );
        },
      );
    } else if (!kIsWeb && File(photo).existsSync()) {
      return Image.file(File(photo), fit: BoxFit.cover);
    } else {
      return DashboardInitials(name);
    }
  }

  Widget _buildDoctorAvatar() {
    final path = Session.instance.photoPath;
    if (path == null || path.isEmpty) {
      return DashboardInitials(Session.instance.displayName);
    }
    if (path.startsWith('/static') || path.startsWith('http')) {
      final String fullUrl = path.startsWith('http')
          ? path
          : '${LocalDb.baseUrl}$path';
      return Image.network(
        fullUrl,
        headers: const {'Bypass-Tunnel-Reminder': 'true'},
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) =>
            DashboardInitials(Session.instance.displayName),
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Center(
            child: SizedBox(
              width: 14,
              height: 14,
              child: EqualizerBars(
                color: context.palette.gold,
                semanticsLabel: 'Loading photo',
              ),
            ),
          );
        },
      );
    } else if (!kIsWeb && File(path).existsSync()) {
      return Image.file(File(path), fit: BoxFit.cover);
    } else {
      return DashboardInitials(Session.instance.displayName);
    }
  }
}

class AssessmentSummary extends StatelessWidget {
  const AssessmentSummary({
    super.key,
    required this.name,
    required this.patientId,
    required this.clinician,
    required this.risk,
  });
  final String name, patientId, clinician, risk;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        name,
        style: TextStyle(
          color: context.palette.ink,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 4),
      Wrap(
        spacing: 10,
        runSpacing: 2,
        children: [
          Text(
            'ID: $patientId',
            style: TextStyle(color: context.palette.secondary, fontSize: 13),
          ),
          Text(
            clinician.toLowerCase().startsWith('dr.')
                ? clinician
                : 'Dr. $clinician',
            style: TextStyle(color: context.palette.secondary, fontSize: 13),
          ),
        ],
      ),
      const SizedBox(height: 8),
      RiskLabel(risk),
    ],
  );
}
