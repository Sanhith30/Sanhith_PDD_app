import 'design.dart';
import 'password_suggestion.dart';
import 'package:flutter/material.dart';
import 'db/local_db.dart';
import 'db/session.dart';

class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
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
    final oldP = _oldPassController.text.trim();
    final newP = _newPassController.text.trim();
    final confP = _confirmPassController.text.trim();

    if (oldP.isEmpty || newP.isEmpty || confP.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please fill all fields')));
      return;
    }

    if (newP != confP) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('New passwords do not match')));
      return;
    }

    if (newP.runes.length < 12) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Password must be at least 12 characters')));
      return;
    }

    if (newP.contains(' ')) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Password cannot contain spaces')));
      return;
    }

    if (!newP.contains(RegExp(r'[A-Za-z]')) || !newP.contains(RegExp(r'[0-9]')) || !newP.contains(RegExp(r'[^A-Za-z0-9]'))) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Password must contain letters, numbers, and a special character')));
      return;
    }

    final email = Session.instance.email ?? '';
    setState(() => _loading = true);
    try {
      final problem = await LocalDb.instance.changePassword(
        email,
        oldP,
        newP,
      );

      if (mounted) {
        if (problem == null) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Password updated')));
          Navigator.pop(context);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(problem)));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      backgroundColor: palette.paper,
      appBar: AppBar(
        title: Text('Change Password',
            style: TextStyle(color: palette.ink, fontSize: 18, fontWeight: FontWeight.w600)),
        backgroundColor: palette.paper,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: palette.ink, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(child: Container(
          constraints: const BoxConstraints(maxWidth: 480),
          padding: const EdgeInsets.all(20),
          decoration: palette.panel,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SectionLead('Change password', icon: Icons.lock_outline_rounded,
              detail: 'Enter your current password and choose a new one.'),
          const SizedBox(height: 26),

          _buildField('Current Password', _oldPassController, _obscureOld, () {
            setState(() => _obscureOld = !_obscureOld);
          }),
          const SizedBox(height: 20),
          _buildField('New Password', _newPassController, _obscureNew, () {
            setState(() => _obscureNew = !_obscureNew);
          }),
          const SizedBox(height: 20),
          _buildField('Confirm New Password', _confirmPassController, _obscureNew, null),

          const SizedBox(height: 40),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed: _loading ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: palette.action, disabledBackgroundColor: palette.actionDeep,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 0,
              ),
              child: _loading 
                ? const SizedBox(width: 20, height: 20, child: EqualizerBars(color: Colors.white, semanticsLabel: 'Updating password'))
                : const Text('Update Password', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ),
        ]))),
      ),
    );
  }

  Widget _buildField(String label, TextEditingController controller, bool obscure, VoidCallback? onToggle) {
    final palette = context.palette;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: palette.ink, fontSize: 13, fontWeight: FontWeight.w600)),
          if (label == 'New Password')
            GestureDetector(
              onTap: _suggestPassphrase,
              child: Row(mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.vpn_key_rounded, color: palette.gold, size: 12),
                  SizedBox(width: 4),
                  Text(
                    'Suggest Password',
                    style: TextStyle(
                      color: palette.gold,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      const SizedBox(height: 8),
      Container(
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: Colors.black.withAlpha((255 * 0.03).round()), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: TextField(
          controller: controller,
          obscureText: obscure,
          style: const TextStyle(fontSize: 15),
          decoration: InputDecoration(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            border: InputBorder.none,
            hintText: '••••••••',
            hintStyle: TextStyle(color: palette.secondary),
            suffixIcon: onToggle != null 
              ? IconButton(icon: Icon(obscure ? Icons.visibility_off_rounded : Icons.visibility_rounded, color: palette.secondary, size: 20), onPressed: onToggle)
              : null,
          ),
        ),
      ),
    ]);
  }
}
