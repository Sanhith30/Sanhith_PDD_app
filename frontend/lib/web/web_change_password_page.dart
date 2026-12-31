import '../design.dart';
import '../password_suggestion.dart';
import 'package:flutter/material.dart';
import '../db/local_db.dart';
import '../db/session.dart';

class WebChangePasswordPage extends StatefulWidget {
  const WebChangePasswordPage({super.key});

  @override
  State<WebChangePasswordPage> createState() => _WebChangePasswordPageState();
}

class _WebChangePasswordPageState extends State<WebChangePasswordPage> {
  final _oldPassController = TextEditingController();
  final _newPassController = TextEditingController();
  final _confirmPassController = TextEditingController();
  bool _loading = false;
  bool _obscureOld = true;
  bool _obscureNew = true;


  void _suggestPassphrase() {
    final suggestion = suggestPassword();
    setState(() {
      _newPassController.text = suggestion;
      _confirmPassController.text = suggestion;
    });
    
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Password suggestion added.'), backgroundColor: Colors.green)
    );
  }

  Future<void> _submit() async {
    final oldP = _oldPassController.text;
    final newP = _newPassController.text;
    final confP = _confirmPassController.text;

    if (oldP.isEmpty || newP.isEmpty || confP.isEmpty) {
      _error('Please fill all fields');
      return;
    }

    if (newP != confP) {
      _error('New passwords do not match');
      return;
    }

    if (newP.runes.length < 12) {
      _error('Password must be at least 12 characters');
      return;
    }

    if (newP.contains(' ')) {
      _error('Password cannot contain spaces');
      return;
    }

    if (!newP.contains(RegExp(r'[A-Za-z]')) || !newP.contains(RegExp(r'[0-9]')) || !newP.contains(RegExp(r'[^A-Za-z0-9]'))) {
      _error('Password must contain letters, numbers, and a special character');
      return;
    }

    setState(() => _loading = true);

    try {
      final problem = await LocalDb.instance.changePassword(
        Session.instance.email ?? '',
        oldP,
        newP,
      );

      if (!mounted) return;
      if (problem == null) {
        _oldPassController.clear();
        _newPassController.clear();
        _confirmPassController.clear();
        _success('Password changed successfully');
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
    final palette = context.palette;
    return Scaffold(
      backgroundColor: palette.paper,
      appBar: AppBar(
        title: Text('Change password', style: TextStyle(color: palette.ink, fontWeight: FontWeight.w700)),
        backgroundColor: palette.paper,
        elevation: 0,
        iconTheme: IconThemeData(color: palette.ink),
      ),
      body: SingleChildScrollView(child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 480),
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(24),
          decoration: palette.panel,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const SectionLead('Change password', icon: Icons.lock_outline_rounded, detail: 'Enter your current password and choose a new one.'),
              const SizedBox(height: 32),

              _buildLabel('Current Password'),
              const SizedBox(height: 8),
              _buildTextField(
                controller: _oldPassController,
                hint: 'Enter current password',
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
                controller: _newPassController,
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
                controller: _confirmPassController,
                hint: 'Confirm new password',
                obscure: _obscureNew,
                suffix: GestureDetector(
                  onTap: () => setState(() => _obscureNew = !_obscureNew),
                  child: Icon(_obscureNew ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18, color: palette.secondary),
                ),
              ),
              const SizedBox(height: 10),
              Center(
                child: TextButton.icon(
                  onPressed: _suggestPassphrase,
                  icon: Icon(Icons.psychology_alt_outlined, size: 16, color: palette.brand),
                  label: Text('Suggest Secure Password', style: TextStyle(color: palette.brand, fontWeight: FontWeight.bold, fontSize: 12)),
                ),
              ),
              const SizedBox(height: 28),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _loading ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.action, disabledBackgroundColor: palette.actionDeep,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: _loading
                      ? const SizedBox(width: 20, height: 20, child: EqualizerBars(color: Colors.white, semanticsLabel: 'Updating password'))
                      : const Text('Save password', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      )),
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
