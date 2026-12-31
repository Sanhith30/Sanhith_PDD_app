import '../app_info.dart';
import '../design.dart';
import '../appearance.dart';
import 'clinical_switch.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../db/local_db.dart';
import '../db/session.dart';

class WebSettingsPage extends StatefulWidget {
  const WebSettingsPage({super.key});

  @override
  State<WebSettingsPage> createState() => _WebSettingsPageState();
}

class _WebSettingsPageState extends State<WebSettingsPage> {

  bool _notifHigh   = true;
  bool _autoRefresh = false;
  bool _compactView = false;
  String _dept = 'Oral Medicine & Radiology';
  final _facilityController = TextEditingController();
  
  bool _requireConsent = false;
  bool _academicSharing = false;
  double get _cacheSize => PaintingBinding.instance.imageCache.currentSizeBytes / (1024 * 1024);
  int? _pingLatency;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _facilityController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final latency = await LocalDb.instance.pingServer();
    if (!mounted) return;
    setState(() {
      _notifHigh = prefs.getBool('pref_notif_high') ?? true;
      _autoRefresh = prefs.getBool('pref_auto_refresh') ?? false;
      _compactView = prefs.getBool('pref_compact_view') ?? false;
      _dept = prefs.getString('pref_dept') ?? 'Oral Medicine & Radiology';
      _facilityController.text = prefs.getString('pref_facility_id') ?? 'SVDC-MAIN';
      _requireConsent = prefs.getBool('pref_require_consent') ?? false;
      _academicSharing = prefs.getBool('pref_academic_sharing') ?? false;
      _pingLatency = latency;
    });
  }

  Future<void> _saveSetting(String key, dynamic val) async {
    final prefs = await SharedPreferences.getInstance();
    if (val is bool) {
      await prefs.setBool(key, val);
    } else if (val is String) {
      await prefs.setString(key, val);
    }
  }

  void _logout() {
    Session.instance.clear();
    Navigator.pushNamedAndRemoveUntil(context, '/login', (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 720 ? 14 : 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Wrap(
            alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'System Settings',
                    style: context.palette.header,
                  ),

                ],
              ),
              ElevatedButton.icon(
                onPressed: _logout,
                icon: const Icon(Icons.logout_rounded, color: Colors.white, size: 18),
                label: const Text('Sign out', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Sentry.high,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 26),

          // Responsive Double Column Layout
          ClinicalColumns(
              minWidth: 900,
              children: [
                // Left Column
              Expanded(
                child: Column(
                  children: [
                    const AppearanceSetting(),
                    const SizedBox(height: 20),
                    _buildClinicalOpsCard(),
                    const SizedBox(height: 20),
                    _buildFacilityCard(),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              // Right Column
              Expanded(
                child: Column(
                  children: [
                    _buildConsentSecurityCard(),
                    const SizedBox(height: 20),
                    _buildSystemDiagCard(),
                    const SizedBox(height: 14),
                    const PolicyLinks(footer: true),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildClinicalOpsCard() {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLead('Case preferences', icon: Icons.tune_rounded),
          const SizedBox(height: 20),
          _buildSwitchTile(
            'High-Risk Alerts',
            'Show high-risk cases in dashboard alerts.',
            _notifHigh,
            (val) {
              setState(() => _notifHigh = val);
              _saveSetting('pref_notif_high', val);
            },
          ),
          Divider(height: 24, color: palette.line),
          _buildSwitchTile(
            'Auto-Refresh Lists',
            'Save a preference for refreshing the case list.',
            _autoRefresh,
            (val) {
              setState(() => _autoRefresh = val);
              _saveSetting('pref_auto_refresh', val);
            },
          ),
          Divider(height: 24, color: palette.line),
          _buildSwitchTile(
            'Compact History View',
            'Use smaller rows in case history.',
            _compactView,
            (val) {
              setState(() => _compactView = val);
              _saveSetting('pref_compact_view', val);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFacilityCard() {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLead('Facility & Department', icon: Icons.apartment_rounded),
          const SizedBox(height: 20),
          Text('Registered Department', style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(color: palette.field, borderRadius: Sentry.radius, border: Border.all(color: palette.line)),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: const [
                  'Oral Medicine & Radiology',
                  'Oral & Maxillofacial Pathology',
                  'Periodontics',
                  'General Dentistry'
                ].contains(_dept)
                    ? _dept
                    : 'Oral Medicine & Radiology',
                isExpanded: true,
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _dept = val);
                    _saveSetting('pref_dept', val);
                  }
                },
                items: const [
                  DropdownMenuItem(value: 'Oral Medicine & Radiology', child: Text('Oral Medicine & Radiology', style: TextStyle(fontSize: 13.5))),
                  DropdownMenuItem(value: 'Oral & Maxillofacial Pathology', child: Text('Oral & Maxillofacial Pathology', style: TextStyle(fontSize: 13.5))),
                  DropdownMenuItem(value: 'Periodontics', child: Text('Periodontics', style: TextStyle(fontSize: 13.5))),
                  DropdownMenuItem(value: 'General Dentistry', child: Text('General Dentistry', style: TextStyle(fontSize: 13.5))),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text('Facility Identifier', style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextField(
            controller: _facilityController,
            style: const TextStyle(fontSize: 13.5),
            decoration: InputDecoration(
              fillColor: palette.paper,
              filled: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: palette.line)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: palette.brand)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
            onChanged: (val) => _saveSetting('pref_facility_id', val),
          ),
        ],
      ),
    );
  }

  Widget _buildConsentSecurityCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: context.palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLead('Patient Consent & Privacy', icon: Icons.verified_user_outlined),
          const SizedBox(height: 20),
          _buildSwitchTile(
            'Enforce Digital Consent',
            'Show the checklist before patient photos and case submission.',
            _requireConsent,
            (val) {
              setState(() => _requireConsent = val);
              _saveSetting('pref_require_consent', val);
            },
          ),
          Divider(height: 24, color: context.palette.line),
          _buildSwitchTile(
            'Academic Data Share',
            'Preference only. Exports can contain patient identifiers.',
            _academicSharing,
            (val) {
              setState(() => _academicSharing = val);
              _saveSetting('pref_academic_sharing', val);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSystemDiagCard() {
    final palette = context.palette;
    final pingText = _pingLatency != null ? '$_pingLatency ms' : 'Offline';
    final pingColor = _pingLatency != null ? (_pingLatency! < 150 ? palette.low : palette.intermediate) : palette.high;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLead('System Diagnostics', icon: Icons.monitor_heart_outlined),
          const SizedBox(height: 20),
          Wrap(
            alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Image cache', style: TextStyle(color: palette.ink, fontSize: 14, fontWeight: FontWeight.bold)),
                  SizedBox(height: 4),
                  Text('Remove unused images from memory.', style: TextStyle(color: palette.secondary, fontSize: 12)),
                ],
              ),
              OutlinedButton(
                onPressed: () {
                  setState(PaintingBinding.instance.imageCache.clear);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cleared unused images from memory.')));
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: palette.brand,
                  side: BorderSide(color: palette.line),
                  shape: const RoundedRectangleBorder(borderRadius: Sentry.radius),
                ),
                child: Text('Clear (${_cacheSize.toStringAsFixed(1)} MB)'),
              ),
            ],
          ),
          Divider(height: 24, color: palette.line),
          Wrap(
            alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Server response', style: TextStyle(color: palette.ink, fontSize: 14, fontWeight: FontWeight.bold)),
                  SizedBox(height: 4),
                  Text('Last response time', style: TextStyle(color: palette.secondary, fontSize: 12)),
                ],
              ),
              Text(pingText, style: TextStyle(color: pingColor, fontWeight: FontWeight.bold, fontSize: 14.5)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSwitchTile(String title, String subtitle, bool val, ValueChanged<bool> onChanged) {
    final palette = context.palette;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(color: palette.ink, fontSize: 14, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(subtitle, style: TextStyle(color: palette.secondary, fontSize: 12.5)),
            ],
          ),
        ),
        clinicalSwitch(context,
          value: val,
          tint: palette.brand,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
