import '../design.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'web_dashboard.dart';
import 'web_analytics_page.dart';
import 'web_history_screen.dart';
import 'web_settings_page.dart';
import 'web_profile_page.dart';

class WebMainScaffold extends StatefulWidget {
  const WebMainScaffold({super.key});

  @override
  State<WebMainScaffold> createState() => _WebMainScaffoldState();
}

class _WebMainScaffoldState extends State<WebMainScaffold> {
  int _currentIndex = 0;
  bool _collapsed = false;
  bool _railChanged = false;

  @override
  void initState() {
    super.initState();
    _restoreSidebar();
  }

  Future<void> _restoreSidebar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted &&
          !_railChanged &&
          prefs.getBool('sidebar_compact') == true) {
        setState(() => _collapsed = true);
      }
    } catch (_) {
      // Private browsing can restrict local preferences.
    }
  }

  Future<void> _toggleSidebar() async {
    _railChanged = true;
    setState(() => _collapsed = !_collapsed);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('sidebar_compact', _collapsed);
    } catch (_) {
      // The sidebar is still usable for this browser session.
    }
  }

  final List<Widget> _pages = [
    const WebDashboardPage(),
    const WebAnalyticsPage(),
    const WebHistoryScreen(),
    const WebSettingsPage(),
    const WebProfilePage(),
  ];

  static const _items = [
    ('Dashboard', Icons.dashboard_outlined),
    ('Analytics', Icons.trending_up_rounded),
    ('Case history', Icons.history),
    ('Settings', Icons.settings_outlined),
    ('Profile', Icons.person_outline),
  ];

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 1140 && size.height >= 560;
    final page = _pages[_currentIndex];
    return Scaffold(
      appBar: wide || _currentIndex == 0
          ? null
          : AppBar(
              title: const Text('Oral Sentry', style: TextStyle(fontSize: 18)),
              actions: [
                TextButton.icon(
                  onPressed: _newCase,
                  icon: const Icon(Icons.add),
                  label: const Text('New case'),
                ),
              ],
            ),
      bottomNavigationBar: wide
          ? null
          : NavigationDock(
              index: _currentIndex,
              compact: true,
              onSelect: _select,
              destinations: [
                for (final item in _items)
                  NavigationDestination(
                    icon: Icon(item.$2),
                    label: item.$1 == 'Case history' ? 'History' : item.$1,
                  ),
              ],
            ),
      body: CallbackShortcuts(
        bindings: {
          if (wide)
            for (final (i, key) in const [
              LogicalKeyboardKey.digit1,
              LogicalKeyboardKey.digit2,
              LogicalKeyboardKey.digit3,
              LogicalKeyboardKey.digit4,
              LogicalKeyboardKey.digit5,
            ].indexed)
              SingleActivator(key, alt: true): () => _select(i),
        },
        child: Focus(
          autofocus: true,
          skipTraversal: true,
          child: SafeArea(
            child: Row(
              children: [
                if (wide) _sidebar(context),
                Expanded(
                  key: const ValueKey('current-page'),
                  child: Title(
                    color: Sentry.brand,
                    title: '${_items[_currentIndex].$1} | Saveetha Oral Sentry',
                    child: WorkspaceSwitcher(index: _currentIndex, child: page),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sidebar(BuildContext context) {
    final palette = context.palette;
    final duration = SentryMotion.timing(context, 280);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final rowHeight = 54.0 + (textScale - 1).clamp(0.0, 2.0) * 15;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 16, 0, 16),
      child: AnimatedContainer(
        width: _collapsed ? 86 : 230,
        duration: duration,
        curve: SentryMotion.curve,
        decoration: palette.cover.copyWith(
          borderRadius: Sentry.panelRadius,
          boxShadow: palette.lift,
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final compact = box.maxWidth < 188;
            final label = _collapsed ? 'Expand sidebar' : 'Collapse sidebar';
            return Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(10, 22, 10, 12),
                    children: [
                      SizedBox(
                        height: 66,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Material(
                              type: MaterialType.transparency,
                              child: Tooltip(
                                message: 'Go to dashboard',
                                child: InkWell(
                                  onTap: () => _select(0),
                                  borderRadius: Sentry.radius,
                                  child: const EnamelStudy(size: 54),
                                ),
                              ),
                            ),
                            if (!compact) ...[
                              const SizedBox(width: 7),
                              const Expanded(
                                child: FittedBox(
                                  alignment: Alignment.centerLeft,
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    'Saveetha\nOral Sentry',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 19,
                                      height: 1.12,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -.5,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      GlassPane(
                        dark: true,
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Stack(
                            children: [
                              AnimatedPositionedDirectional(
                                duration: duration,
                                curve: SentryMotion.curve,
                                start: 0,
                                end: 0,
                                top: rowHeight * _currentIndex + 2,
                                height: rowHeight - 4,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: Sentry.radius,
                                    border: Border.all(
                                      color: const Color(0x50FFEDCF),
                                    ),
                                    gradient: const LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        Color(0x38FFF3DC),
                                        Color(0x14FFE5D2),
                                      ],
                                    ),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x152E0818),
                                        blurRadius: 10,
                                        offset: Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Container(
                                      width: 3,
                                      height: 19,
                                      decoration: const BoxDecoration(
                                        color: Sentry.champagne,
                                        borderRadius: Sentry.radius,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Material(
                                type: MaterialType.transparency,
                                child: Column(
                                  children: [
                                    for (final (index, item) in _items.indexed)
                                      _destination(
                                        context,
                                        index,
                                        item,
                                        rowHeight,
                                        compact,
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_currentIndex != 0) ...[
                        const SizedBox(height: 24),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: PressSurface(
                            child: Tooltip(
                              message: compact ? 'New case' : '',
                              child: FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: Sentry.champagne,
                                  foregroundColor: Sentry.ink,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 12,
                                  ),
                                ),
                                onPressed: _newCase,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.add_rounded),
                                    if (!compact) ...[
                                      const SizedBox(width: 8),
                                      const Flexible(child: Text('New case')),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  child: Column(
                    children: [
                      const Divider(height: 20, color: Colors.white24),
                      Material(
                        type: MaterialType.transparency,
                        child: Tooltip(
                          message: label,
                          child: InkWell(
                            borderRadius: Sentry.radius,
                            hoverColor: Colors.white12,
                            focusColor: Colors.white24,
                            onTap: _toggleSidebar,
                            child: SizedBox(
                              height: 48,
                              child: Row(
                                mainAxisAlignment: compact
                                    ? MainAxisAlignment.center
                                    : MainAxisAlignment.start,
                                children: [
                                  if (!compact) const SizedBox(width: 16),
                                  AnimatedRotation(
                                    turns: _collapsed ? .5 : 0,
                                    duration: duration,
                                    curve: SentryMotion.curve,
                                    child: const Icon(
                                      Icons.keyboard_double_arrow_left_rounded,
                                      color: Colors.white,
                                      size: 21,
                                    ),
                                  ),
                                  if (!compact) ...[
                                    const SizedBox(width: 12),
                                    const Flexible(
                                      child: Text(
                                        'Collapse',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _destination(
    BuildContext context,
    int index,
    (String, IconData) item,
    double height,
    bool compact,
  ) {
    final selected = index == _currentIndex;
    final duration = SentryMotion.timing(context, 180);
    return Semantics(
      selected: selected,
      button: true,
      label: item.$1,
      child: Tooltip(
        message: '${item.$1}  ·  Alt + ${index + 1}',
        excludeFromSemantics: true,
        child: InkWell(
          borderRadius: Sentry.radius,
          hoverColor: Colors.white10,
          focusColor: Colors.white24,
          onTap: () => _select(index),
          child: SizedBox(
            height: height,
            child: ExcludeSemantics(
              child: Row(
                mainAxisAlignment: compact
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  if (!compact) const SizedBox(width: 15),
                  AnimatedScale(
                    duration: duration,
                    curve: SentryMotion.curve,
                    scale: selected ? 1.08 : 1,
                    child: Icon(
                      item.$2,
                      size: 21,
                      color: selected ? Sentry.champagne : Colors.white,
                    ),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 13),
                    Expanded(
                      child: AnimatedDefaultTextStyle(
                        duration: duration,
                        style: TextStyle(
                          fontFamily: 'Roboto',
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                        child: Text(
                          item.$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _select(int index) => setState(() => _currentIndex = index);
  void _newCase() => Navigator.pushNamed(context, '/new_case');
}
