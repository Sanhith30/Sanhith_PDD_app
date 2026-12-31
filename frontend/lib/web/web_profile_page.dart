import '../app_info.dart';
import '../design.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../db/local_db.dart';
import '../db/session.dart';

class WebProfilePage extends StatefulWidget {
  const WebProfilePage({super.key});

  @override
  State<WebProfilePage> createState() => _WebProfilePageState();
}

class _WebProfilePageState extends State<WebProfilePage> {

  final _oldPassCtrl  = TextEditingController();
  final _newPassCtrl  = TextEditingController();
  final _confPassCtrl = TextEditingController();

  bool _loading = false;
  bool _savingPhoto = false;
  int _totalCases = 0;
  int _highRisk = 0;
  String _dept = 'Oral Medicine & Radiology';
  String _facilityId = 'SVDC-MAIN';
  String _licenseNo = '';

  bool _obscureOld = true;
  bool _obscureNew = true;
  bool _obscureConf = true;

  @override
  void initState() {
    super.initState();
    _loadProfileData();
  }

  @override
  void dispose() {
    _oldPassCtrl.dispose();
    _newPassCtrl.dispose();
    _confPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadProfileData() async {
    final raw = await LocalDb.instance.getCases(Session.instance.doctorId);
    
    final Map<String, Map<String, dynamic>> uniqueMap = {};
    for (var c in raw) {
      final pid = c['patient_id']?.toString() ?? 'unknown';
      if (!uniqueMap.containsKey(pid)) {
        uniqueMap[pid] = c;
      }
    }
    
    final uniqueCases = uniqueMap.values.toList();
    final high = uniqueCases.where((c) =>
        (c['risk_category'] ?? '').toString().toUpperCase().contains('HIGH')).length;

    final prefs = await SharedPreferences.getInstance();
    final dept = prefs.getString('pref_dept') ?? 'Oral Medicine & Radiology';
    final facility = prefs.getString('pref_facility_id') ?? 'SVDC-MAIN';
    final license = prefs.getString('pref_license_no') ?? '';

    setState(() {
      _totalCases = uniqueCases.length;
      _highRisk = high;
      _dept = dept;
      _facilityId = facility;
      _licenseNo = license;
    });
  }

  Future<void> _pickProfilePhoto() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
    if (mounted && file != null) {
      setState(() => _savingPhoto = true);
      try {
        final bytes = await file.readAsBytes();
        final success = await LocalDb.instance.updateProfilePhoto(
          imageBytes: bytes,
          fileName: file.name,
        );
        if (!mounted) return;
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile photo updated.')));
        }
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to update photo: $e')));
      } finally {
        if (mounted) setState(() => _savingPhoto = false);
      }
    }
  }

  Future<void> _changePassword() async {
    final oldPass = _oldPassCtrl.text;
    final newPass = _newPassCtrl.text;
    final confPass = _confPassCtrl.text;

    if (oldPass.isEmpty || newPass.isEmpty || confPass.isEmpty) {
      _error('Please fill in all password fields.');
      return;
    }
    if (newPass.runes.length < 12) {
      _error('New password must be at least 12 characters.');
      return;
    }
    if (newPass.contains(' ')) {
      _error('Password cannot contain spaces.');
      return;
    }
    if (!newPass.contains(RegExp(r'[A-Za-z]')) || !newPass.contains(RegExp(r'[0-9]')) || !newPass.contains(RegExp(r'[^A-Za-z0-9]'))) {
      _error('Password must contain letters, numbers, and a special character.');
      return;
    }
    if (newPass != confPass) {
      _error('New passwords do not match.');
      return;
    }

    setState(() => _loading = true);
    try {
      final problem = await LocalDb.instance.changePassword(
        Session.instance.email ?? '',
        oldPass,
        newPass,
      );

      if (!mounted) return;
      if (problem == null) {
        _oldPassCtrl.clear();
        _newPassCtrl.clear();
        _confPassCtrl.clear();
        _success('Password updated.');
      } else {
        _error(problem);
      }
    } catch (e) {
      _error(e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _error(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Sentry.high));
  }

  void _success(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.green));
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 720 ? 14 : 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const WorkspaceTitle('Clinician Profile', subtitle: 'Professional details and account security'),
          const SizedBox(height: 26),

          // Double column profile panels
          ClinicalColumns(
              minWidth: 900,
              children: [
                // Left Column: Profile Card & Stats
              Expanded(
                flex: 12,
                child: Column(
                  children: [
                    _buildClinicianCard(),
                    const SizedBox(height: 20),
                    _buildStatsCard(),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              // Right Column: Change Password Card
              Expanded(
                flex: 11,
                child: _buildChangePasswordCard(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildClinicianCard() {
    final palette = context.palette;
    final String photo = Session.instance.photoPath ?? '';
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: palette.cover.copyWith(borderRadius: Sentry.panelRadius, boxShadow: palette.lift),
      child: Row(
        children: [
          // Profile image
          Stack(
            children: [
              Container(
                width: 82, height: 82,
                decoration: BoxDecoration(
                  color: palette.paper,
                  shape: BoxShape.circle,
                  border: Border.all(color: palette.gold.withAlpha((255 * 0.5).round()), width: 2),
                  image: photo.isNotEmpty
                      ? DecorationImage(
                          image: NetworkImage(LocalDb.resolveUrl(photo)),
                          fit: BoxFit.cover,
                        )
                      : null,
                ),
                child: photo.isEmpty ? Icon(Icons.person_rounded, color: palette.secondary, size: 38) : null,
              ),
              Positioned(
                bottom: 0, right: 0,
                child: Container(
                  width: 40, height: 40,
                  decoration: BoxDecoration(color: palette.action, shape: BoxShape.circle),
                  child: IconButton(
                    tooltip: 'Change profile photo',
                    onPressed: _savingPhoto ? null : _pickProfilePhoto,
                    icon: _savingPhoto
                        ? const EqualizerBars(width: 20, color: Colors.white, semanticsLabel: 'Saving photo')
                        : const Icon(Icons.camera_alt_outlined, size: 18, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 16),
          // Description details
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(Session.instance.displayName, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                ProfileEmail(Session.instance.email ?? '', style: const TextStyle(color: Color(0xFFFFEBED), fontSize: 14)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.business_rounded, color: Sentry.champagne, size: 16),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_dept, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500))),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.local_hospital_outlined, color: Sentry.champagne, size: 16),
                    const SizedBox(width: 8),
                    Flexible(child: Text('Facility ID: $_facilityId', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500))),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsCard() {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLead('Screening activity', icon: Icons.insights_rounded),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    Text(_totalCases.toString(), style: TextStyle(color: palette.ink, fontSize: 28, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text('Total Screened', style: TextStyle(color: palette.secondary, fontSize: 12.5)),
                  ],
                ),
              ),
              Container(width: 1, height: 48, color: palette.line),
              Expanded(
                child: Column(
                  children: [
                    Text(_highRisk.toString(), style: TextStyle(color: palette.high, fontSize: 28, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text('High Risk Alerts', style: TextStyle(color: palette.secondary, fontSize: 12.5)),
                  ],
                ),
              ),
              Container(width: 1, height: 48, color: palette.line),
              Expanded(
                child: Column(
                  children: [
                    Text(_licenseNo.isEmpty ? 'Not recorded' : _licenseNo, style: TextStyle(color: palette.brand, fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text('License No.', style: TextStyle(color: palette.secondary, fontSize: 12.5)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChangePasswordCard() {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLead('Change password', icon: Icons.lock_outline_rounded),
          const SizedBox(height: 8),
          Text('Enter your current password and choose a new one.', style: TextStyle(color: palette.secondary, fontSize: 13)),
          const SizedBox(height: 28),

          _buildLabel('Current Password'),
          const SizedBox(height: 8),
          _buildTextField(
            controller: _oldPassCtrl,
            hint: 'Enter old password',
            obscure: _obscureOld,
            suffix: GestureDetector(
              onTap: () => setState(() => _obscureOld = !_obscureOld),
              child: Icon(_obscureOld ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18, color: palette.secondary),
            ),
          ),
          const SizedBox(height: 20),

          _buildLabel('New Password'),
          const SizedBox(height: 8),
          _buildTextField(
            controller: _newPassCtrl,
            hint: 'Enter new password',
            obscure: _obscureNew,
            suffix: GestureDetector(
              onTap: () => setState(() => _obscureNew = !_obscureNew),
              child: Icon(_obscureNew ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18, color: palette.secondary),
            ),
          ),
          const SizedBox(height: 20),

          _buildLabel('Confirm New Password'),
          const SizedBox(height: 8),
          _buildTextField(
            controller: _confPassCtrl,
            hint: 'Confirm new password',
            obscure: _obscureConf,
            suffix: GestureDetector(
              onTap: () => setState(() => _obscureConf = !_obscureConf),
              child: Icon(_obscureConf ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18, color: palette.secondary),
            ),
          ),
          const SizedBox(height: 32),

          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _loading || _savingPhoto ? null : _changePassword,
              style: ElevatedButton.styleFrom(
                backgroundColor: palette.action, disabledBackgroundColor: palette.actionDeep,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: _loading
                  ? const SizedBox(width: 20, height: 20, child: EqualizerBars(color: Colors.white, semanticsLabel: 'Updating password'))
                  : const Text('Update password', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLabel(String text) => Text(text, style: TextStyle(color: context.palette.ink, fontSize: 13, fontWeight: FontWeight.bold));

  Widget _buildTextField({required TextEditingController controller, required String hint, bool obscure = false, Widget? suffix}) {
    final palette = context.palette;
    return Container(
      decoration: BoxDecoration(color: palette.paper, borderRadius: BorderRadius.circular(10), border: Border.all(color: palette.line)),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        style: const TextStyle(fontSize: 14),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: palette.secondary),
          suffixIcon: suffix != null ? Padding(padding: const EdgeInsets.only(right: 14), child: suffix) : null,
          suffixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 40),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
      ),
    );
  }
}
