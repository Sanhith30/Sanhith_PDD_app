import 'design.dart';
import 'package:flutter/material.dart';
import 'dashboard.dart';
import 'analytics_page.dart';
import 'history_screen.dart';
import 'settings_page.dart';
import 'profile_page.dart';
import 'db/local_db.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  int _currentIndex = 0;
  bool _showTour = false;
  int _tourStep = 0;

  @override
  void initState() {
    super.initState();
    _checkTour();
  }

  Future<void> _checkTour() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final shouldShow = prefs.getBool('show_tour_next') ?? false;

      if (shouldShow && mounted) {
        setState(() => _showTour = true);
        // Clear flag immediately so it never shows again
        await prefs.setBool('show_tour_next', false);
      }
    } catch (_) {}
  }

  late final List<Widget> _pages = [
    DashboardPage(onHistory: () => setState(() => _currentIndex = 2)),
    const AnalyticsPage(),
    const HistoryScreen(),
    const SettingsPage(),
    const ProfilePage(),
  ];

  final List<Map<String, dynamic>> _tourData = [
    {
      't': 'Dashboard',
      'd': 'Start a case or review recent assessments.',
      'index': 0,
      'align': Alignment.center,
    },
    {
      't': 'Analytics',
      'd': 'Compare risk levels across your cases.',
      'index': 1,
      'align': const Alignment(0, 0.6), // Points to Progress tab
    },
    {
      't': 'Case History',
      'd': 'Find previous assessments by name or patient ID.',
      'index': 2,
      'align': const Alignment(0, 0.6), // Points to Insights tab
    },
    {
      't': 'Settings',
      'd': 'Manage clinic preferences and account settings.',
      'index': 3,
      'align': const Alignment(0, 0.6), // Points to Reports tab
    },
    {
      't': 'Clinician Profile',
      'd': 'Update your profile and password.',
      'index': 4,
      'align': const Alignment(0, 0.6), // Points to Profile tab
    },
  ];

  void _nextStep() async {
    SentryMotion.select(context);
    if (_tourStep < _tourData.length - 1) {
      setState(() {
        _tourStep++;
        _currentIndex = _tourData[_tourStep]['index'] as int;
      });
    } else {
      await LocalDb.instance.markTourDone();
      if (mounted) {
        setState(() {
          _showTour = false;
          _currentIndex = 0; // Return to home
        });
      }
    }
  }

  void _prevStep() {
    SentryMotion.select(context);
    if (_tourStep > 0) {
      setState(() {
        _tourStep--;
        _currentIndex = _tourData[_tourStep]['index'] as int;
      });
    }
  }

  Future<bool?> _showExitConfirmationDialog() async {
    return showClinicalDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          backgroundColor: context.palette.paper,
          title: Row(
            children: [
              Icon(Icons.exit_to_app_rounded, color: context.palette.brand),
              SizedBox(width: 10),
              Text(
                'Exit Application',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: context.palette.ink,
                ),
              ),
            ],
          ),
          content: Text(
            'Are you sure you want to close Saveetha Oral Sentry?',
            style: TextStyle(fontSize: 13, color: context.palette.ink),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(
                'Cancel',
                style: TextStyle(
                  color: context.palette.secondary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: context.palette.action,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text(
                'Exit',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (_currentIndex != 0) {
          setState(() {
            _currentIndex = 0;
          });
        } else {
          final shouldExit = await _showExitConfirmationDialog();
          if (shouldExit == true && context.mounted) {
            Navigator.of(context).pop();
          }
        }
      },
      child: Stack(
        children: [
          Scaffold(
            backgroundColor: context.palette.paper,
            body: WorkspaceSwitcher(
              index: _currentIndex,
              child: _pages[_currentIndex],
            ),
            floatingActionButton: _currentIndex == 0
                ? null
                : PressSurface(
                    child: FloatingActionButton(
                      tooltip: 'New case',
                      onPressed: () {
                        SentryMotion.select(context);
                        Navigator.pushNamed(context, '/new_case');
                      },
                      backgroundColor: context.palette.action,
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Icon(
                        Icons.add_rounded,
                        color: Colors.white,
                        size: 32,
                      ),
                    ),
                  ),
            floatingActionButtonLocation:
                FloatingActionButtonLocation.miniEndFloat,
            bottomNavigationBar: _buildBottomNav(),
          ),
          if (_showTour) _buildTourOverlay(),
        ],
      ),
    );
  }

  Widget _buildBottomNav() => NavigationDock(
    index: _currentIndex,
    onSelect: (index) => setState(() => _currentIndex = index),
    destinations: const [
      NavigationDestination(
        icon: Icon(Icons.home_outlined),
        selectedIcon: Icon(Icons.home_rounded),
        label: 'Home',
      ),
      NavigationDestination(
        icon: Icon(Icons.trending_up),
        selectedIcon: Icon(Icons.insights_rounded),
        label: 'Analytics',
      ),
      NavigationDestination(icon: Icon(Icons.history), label: 'History'),
      NavigationDestination(
        icon: Icon(Icons.settings_outlined),
        selectedIcon: Icon(Icons.settings_rounded),
        label: 'Settings',
      ),
      NavigationDestination(
        icon: Icon(Icons.person_outline),
        selectedIcon: Icon(Icons.person_rounded),
        label: 'Profile',
      ),
    ],
  );

  Widget _buildTourOverlay() {
    final palette = context.palette;
    final step = _tourData[_tourStep];
    final last = _tourStep == _tourData.length - 1;
    return Material(
      color: const Color(0x9C24131C),
      child: SafeArea(
        child: Align(
          alignment: step['align'] as Alignment,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: PanelEntrance(
              key: ValueKey(_tourStep),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 400),
                decoration: palette.panel,
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        for (var i = 0; i < _tourData.length; i++)
                          Expanded(
                            child: AnimatedContainer(
                              duration: SentryMotion.timing(context),
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              height: 4,
                              decoration: BoxDecoration(
                                color: i <= _tourStep
                                    ? palette.brand
                                    : palette.line,
                                borderRadius: Sentry.radius,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Text(
                      step['t'] as String,
                      style: palette.header.copyWith(
                        color: palette.ink,
                        fontSize: 22,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      step['d'] as String,
                      style: TextStyle(
                        color: palette.secondary,
                        height: 1.5,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (_tourStep > 0)
                          TextButton(
                            onPressed: _prevStep,
                            child: const Text('Previous'),
                          ),
                        Text(
                          '${_tourStep + 1} of ${_tourData.length}',
                          style: TextStyle(color: palette.secondary),
                        ),
                        FilledButton(
                          onPressed: _nextStep,
                          child: Text(last ? 'Done' : 'Next'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
