import '../design.dart';
import 'dart:async';
import '../password_suggestion.dart';
import 'package:flutter/material.dart';
import '../db/local_db.dart';

class WebForgotPasswordPage extends StatefulWidget {
  const WebForgotPasswordPage({super.key});

  @override
  State<WebForgotPasswordPage> createState() => _WebForgotPasswordPageState();
}

class _WebForgotPasswordPageState extends State<WebForgotPasswordPage>
    with SingleTickerProviderStateMixin {
  final _emailCtrl   = TextEditingController();
  final _newPassCtrl = TextEditingController();
  
  final List<TextEditingController> _otpControllers = List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _otpFocusNodes = List.generate(6, (_) => FocusNode());
  
  final _emailFocus   = FocusNode();
  final _newPassFocus = FocusNode();

  bool _loading   = false;
  bool _otpSent   = false;
  bool _completed = false;
  bool _obscurePass = true;
  
  Timer? _countdownTimer;
  int _secondsRemaining = 600; // 10 minutes expiry timer


  late AnimationController _animCtrl;
  late Animation<double>   _fade;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
        duration: const Duration(milliseconds: 160), vsync: this)
      ..forward();
    _fade = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _newPassCtrl.dispose();
    for (var c in _otpControllers) {
      c.dispose();
    }
    for (var f in _otpFocusNodes) {
      f.dispose();
    }
    _emailFocus.dispose();
    _newPassFocus.dispose();
    _animCtrl.dispose();
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    setState(() {
      _secondsRemaining = 600;
    });
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining > 0) {
        setState(() {
          _secondsRemaining--;
        });
      } else {
        setState(() {
          _countdownTimer?.cancel();
        });
      }
    });
  }

  String _formatTime(int totalSeconds) {
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  void _suggestPassphrase() {
    final suggestion = suggestPassword();
    setState(() {
      _newPassCtrl.text = suggestion;
    });
    _success('Password suggestion added.');
  }

  String get _otpCode => _otpControllers.map((c) => c.text.trim()).join();

  Future<void> _requestOtp() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !RegExp(r'^[\w\.\-]+@gmail\.com$').hasMatch(email.toLowerCase())) {
      _error('Use a Gmail address ending in @gmail.com.'); return;
    }
    
    setState(() => _loading = true);
    final result = await LocalDb.instance.requestPasswordReset(email);
    
    if (mounted) {
      setState(() => _loading = false);
      if (result['success'] == true) {
        setState(() => _otpSent = true);
        _startCountdown();
        _success('If this address is registered, check Gmail for a code.');
      } else {
        _error(result['message'] as String? ?? 'Failed to send code.');
      }
    }
  }

  Future<void> _confirmReset() async {
    final email = _emailCtrl.text.trim();
    final otp   = _otpCode;
    final pass  = _newPassCtrl.text.trim();

    if (otp.length != 6) { _error('Enter the 6-digit code sent to Gmail.'); return; }
    if (_secondsRemaining <= 0) { _error('Code has expired. Please request a new one.'); return; }
    if (pass.runes.length < 12) { _error('New password must be at least 12 characters.'); return; }
    if (pass.contains(' ')) { _error('Password cannot contain spaces.'); return; }
    if (!pass.contains(RegExp(r'[A-Za-z]')) || !pass.contains(RegExp(r'[0-9]')) || !pass.contains(RegExp(r'[^A-Za-z0-9]'))) {
      _error('Password must contain letters, numbers, and a special character.'); return;
    }

    setState(() => _loading = true);
    final problem = await LocalDb.instance.confirmPasswordReset(email, otp, pass);
    
    if (mounted) {
      setState(() => _loading = false);
      if (problem == null) {
        _countdownTimer?.cancel();
        setState(() => _completed = true);
      } else {
        _error(problem);
      }
    }
  }

  void _error(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: Sentry.high,
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.all(16),
    ));
  }

  void _success(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: Sentry.low,
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.all(16),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      backgroundColor: palette.paper,
      body: FadeTransition(
        opacity: _fade,
        child: Row(
          children: [
            if (MediaQuery.sizeOf(context).width >= 960 && MediaQuery.sizeOf(context).height > 480)
              const Expanded(flex: 10, child: BrandPanel()),
            // Right Panel (Form)
            Expanded(
              flex: 11,
              child: Container(
                color: palette.paper,
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 480),
                      padding: const EdgeInsets.all(20),
                      decoration: palette.panel,
                      child: _completed ? _buildCompletedUI() : (_otpSent ? _buildOtpUI() : _buildEmailUI()),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmailUI() {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Forgot Password', style: palette.header),
        const SizedBox(height: 8),
        Text('Enter your registered Gmail address to receive a verification code.', style: TextStyle(color: palette.secondary, fontSize: 13.5)),
        const SizedBox(height: 32),
        _buildLabel('Email Address'),
        const SizedBox(height: 8),
        _buildTextField(
          controller: _emailCtrl,
          focusNode: _emailFocus,
          hint: 'clinician@gmail.com',
          icon: Icons.mail_outline_rounded,
          keyboardType: TextInputType.emailAddress,
          onSubmit: (_) => _requestOtp(),
        ),
        const SizedBox(height: 32),
        _buildPrimaryButton(label: 'Send Verification Code', action: _requestOtp),
        const SizedBox(height: 20),
        Center(
          child: TextButton(
            onPressed: () => Navigator.pushReplacementNamed(context, '/login'),
            child: Text('Back to Login', style: TextStyle(color: palette.brand, fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }

  Widget _buildOtpUI() {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Enter verification code', style: palette.header),
        const SizedBox(height: 8),
        Text('Check the inbox for ${_emailCtrl.text}.', style: TextStyle(color: palette.secondary, fontSize: 13)),
        const SizedBox(height: 6),
        Row(
          children: [
            Icon(Icons.timer_outlined, color: palette.gold, size: 14),
            const SizedBox(width: 6),
            Text('Expires in ${_formatTime(_secondsRemaining)}', style: TextStyle(color: palette.wine, fontSize: 12.5, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 32),
        _buildLabel('6-Digit Code'),
        const SizedBox(height: 8),
        _buildOtpFields(),
        const SizedBox(height: 24),
        _buildLabel('New Password'),
        const SizedBox(height: 8),
        _buildTextField(
          controller: _newPassCtrl,
          focusNode: _newPassFocus,
          hint: '••••••••',
          icon: Icons.lock_outline_rounded,
          obscure: _obscurePass,
          suffixIcon: GestureDetector(
            onTap: () => setState(() => _obscurePass = !_obscurePass),
            child: Icon(_obscurePass ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: palette.secondary, size: 18),
          ),
          onSubmit: (_) => _confirmReset(),
        ),
        const SizedBox(height: 10),
        Center(
          child: TextButton.icon(
            onPressed: _suggestPassphrase,
            icon: Icon(Icons.psychology_alt_outlined, size: 16, color: palette.brand),
            label: Text('Suggest Secure Password', style: TextStyle(color: palette.brand, fontWeight: FontWeight.bold, fontSize: 12)),
          ),
        ),
        const SizedBox(height: 24),
        _buildPrimaryButton(label: 'Reset Password', action: _confirmReset),
        const SizedBox(height: 20),
        Center(
          child: TextButton(
            onPressed: () {
              setState(() {
                _otpSent = false;
                _countdownTimer?.cancel();
              });
            },
            child: Text('Request New Code', style: TextStyle(color: palette.secondary, fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }

  Widget _buildCompletedUI() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 72, height: 72,
          decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.green),
          child: const Icon(Icons.check_rounded, color: Colors.white, size: 40),
        ),
        const SizedBox(height: 24),
        Text('Password Reset Successful', style: TextStyle(color: context.palette.ink, fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        Text('Your password has been successfully updated.', textAlign: TextAlign.center, style: TextStyle(color: context.palette.secondary, fontSize: 13.5)),
        const SizedBox(height: 32),
        _buildPrimaryButton(
          label: 'Continue to Login',
          action: () => Navigator.pushReplacementNamed(context, '/login'),
        ),
      ],
    );
  }

  Widget _buildOtpFields() {
    final palette = context.palette;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: List.generate(6, (index) {
        return SizedBox(
          width: 50,
          height: 52,
          child: TextField(
            controller: _otpControllers[index],
            focusNode: _otpFocusNodes[index],
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: palette.ink),
            maxLength: 1,
            decoration: InputDecoration(
              counterText: '',
              fillColor: palette.field,
              filled: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: palette.line)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: palette.brand)),
            ),
            onChanged: (val) {
              if (val.isNotEmpty && index < 5) {
                _otpFocusNodes[index + 1].requestFocus();
              }
              if (val.isEmpty && index > 0) {
                _otpFocusNodes[index - 1].requestFocus();
              }
            },
          ),
        );
      }),
    );
  }

  Widget _buildLabel(String text) => Text(text,
      style: TextStyle(color: context.palette.ink, fontSize: 13,
          fontWeight: FontWeight.bold, letterSpacing: 0.2));

  Widget _buildTextField({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String hint,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    bool obscure = false,
    Widget? suffixIcon,
    Function(String)? onSubmit,
  }) {
    return AnimatedBuilder(
      animation: focusNode,
      builder: (context, _) {
        final focused = focusNode.hasFocus;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: focused ? context.palette.surface : context.palette.field,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: focused ? context.palette.brand.withAlpha((255 * 0.5).round()) : context.palette.line,
                width: focused ? 1.5 : 1.0),
          ),
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            keyboardType: keyboardType,
            obscureText: obscure,
            onSubmitted: onSubmit,
            style: TextStyle(color: context.palette.ink, fontSize: 14.5),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: context.palette.secondary, fontSize: 14),
              prefixIcon: Padding(
                padding: const EdgeInsets.only(left: 14, right: 10),
                child: Icon(icon, size: 18, color: focused ? context.palette.brand : context.palette.secondary),
              ),
              prefixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              suffixIcon: suffixIcon != null ? Padding(padding: const EdgeInsets.only(right: 14), child: suffixIcon) : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPrimaryButton({required String label, required VoidCallback action}) {
    final palette = context.palette;
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _loading ? null : action,
          borderRadius: BorderRadius.circular(14),
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [palette.action, palette.actionEnd],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(color: palette.brand.withAlpha((255 * 0.3).round()), blurRadius: 16, offset: const Offset(0, 6)),
              ],
            ),
            child: Center(
              child: _loading
                  ? const SizedBox(width: 22, height: 22,
                      child: EqualizerBars(color: Colors.white, semanticsLabel: 'Processing request'))
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(child: Text(label,
                            style: const TextStyle(color: Colors.white,
                                fontSize: 15, fontWeight: FontWeight.bold))),
                        const SizedBox(width: 8),
                        const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 16),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
