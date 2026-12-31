import 'design.dart';
import 'dart:async';
import 'password_suggestion.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'db/local_db.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  FORGOT PASSWORD PAGE  ·  Screen 20
// ─────────────────────────────────────────────────────────────────────────────

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage>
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
        Future.delayed(const Duration(seconds: 3), () {
          if (mounted) {
            Navigator.pushReplacementNamed(context, '/login');
          }
        });
      } else {
        _error(problem);
      }
    }
  }

  void _success(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        const Icon(Icons.check_circle_outline, color: Colors.white, size: 16),
        const SizedBox(width: 8),
        Expanded(child: Text(msg, style: const TextStyle(color: Colors.white))),
      ]),
      backgroundColor: Colors.green.shade700,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
    ));
  }

  void _error(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        const Icon(Icons.error_outline, color: Colors.white, size: 16),
        const SizedBox(width: 8),
        Expanded(child: Text(msg, style: const TextStyle(color: Colors.white))),
      ]),
      backgroundColor: context.palette.action,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.paper,
      body: FadeTransition(
        opacity: _fade,
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(children: [
              _buildHeader(context),
              const SizedBox(height: 28),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _completed 
                    ? _buildSuccess() 
                    : (_otpSent ? _buildOtpForm() : _buildEmailForm()),
              ),
              const SizedBox(height: 24),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 32),
      decoration: context.palette.cover.copyWith(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(26)),
      ),
      child: Column(children: [
        Row(children: [
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back_ios_new_rounded,
                color: Colors.white, size: 18),
          ),
          const Text('Reset Password',
              style: TextStyle(color: Colors.white, fontSize: 17,
                  fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 20),
        Container(
          width: 70, height: 70,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withAlpha((255 * 0.10).round()),
            border: Border.all(color: context.palette.gold.withAlpha((255 * 0.5).round()), width: 1.5),
          ),
          child: const Icon(Icons.lock_reset_rounded,
              color: Colors.white, size: 32),
        ),
        const SizedBox(height: 14),
        Text(_completed ? 'Password changed' : _otpSent ? 'Check your Gmail' : 'Forgot your password?',
            style: TextStyle(color: Colors.white, fontSize: 19,
                fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Text(_completed ? 'Use your new password to sign in.' : _otpSent
            ? 'Enter the verification code and choose a new password.'
            : 'Enter your registered Gmail address to receive a verification code.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white.withAlpha(222),
                fontSize: 12, height: 1.5)),
      ]),
    );
  }

  Widget _buildEmailForm() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: context.palette.panel,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Registered Email',
            style: TextStyle(color: context.palette.ink, fontSize: 12.5,
                fontWeight: FontWeight.w600, letterSpacing: 0.4)),
        const SizedBox(height: 10),

        _buildTextField(
          controller: _emailCtrl,
          focusNode: _emailFocus,
          hint: 'doctor@saveetha.ac.in',
          icon: Icons.mail_outline_rounded,
          onSubmit: (_) => _requestOtp(),
        ),

        const SizedBox(height: 24),

        _buildActionButton(
          label: 'Send Verification Code',
          icon: Icons.send_rounded,
          onTap: _requestOtp,
        ),
      ]),
    );
  }

  Widget _buildOtpInputs() {
    final palette = context.palette;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: List.generate(6, (index) {
        return SizedBox(
          width: 38,
          height: 44,
          child: Container(
            decoration: BoxDecoration(
              color: palette.field,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _otpFocusNodes[index].hasFocus ? palette.brand : palette.line,
                width: _otpFocusNodes[index].hasFocus ? 1.5 : 1,
              ),
            ),
            alignment: Alignment.center,
            child: TextField(
              controller: _otpControllers[index],
              focusNode: _otpFocusNodes[index],
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              maxLength: 1,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: palette.ink),
              decoration: const InputDecoration(
                counterText: "",
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
              onChanged: (value) {
                if (value.isNotEmpty) {
                  if (index < 5) {
                    _otpFocusNodes[index + 1].requestFocus();
                  } else {
                    _otpFocusNodes[index].unfocus();
                  }
                } else {
                  if (index > 0) {
                    _otpFocusNodes[index - 1].requestFocus();
                  }
                }
              },
            ),
          ),
        );
      }),
    );
  }

  Widget _buildOtpForm() {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: palette.panel,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.check_circle, color: palette.tone(Colors.green.shade600, palette.low), size: 14),
          const SizedBox(width: 6),
          Expanded(child: Text('Check the inbox for ${_emailCtrl.text}',
              style: TextStyle(color: palette.tone(Colors.green.shade800, palette.low), fontSize: 12, fontWeight: FontWeight.w600))),
        ]),
        const SizedBox(height: 20),

        // Visual Expiry Banner
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          decoration: BoxDecoration(
            color: _secondsRemaining > 0 
                ? palette.gold.withAlpha((255 * 0.1).round())
                : palette.brand.withAlpha((255 * 0.1).round()),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _secondsRemaining > 0 ? palette.gold.withAlpha((255 * 0.3).round()) : palette.brand.withAlpha((255 * 0.3).round()),
            ),
          ),
          child: Row(
            children: [
              Icon(
                _secondsRemaining > 0 ? Icons.timer_outlined : Icons.timer_off_outlined,
                color: _secondsRemaining > 0 ? palette.gold : palette.brand,
                size: 16,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _secondsRemaining > 0 
                      ? 'Verification code expires in ${_formatTime(_secondsRemaining)}'
                      : 'Code expired. Please request a new one.',
                  style: TextStyle(
                    color: _secondsRemaining > 0 ? palette.ink : palette.brand,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        
        Text('Verification Code',
            style: TextStyle(color: palette.ink, fontSize: 12.5,
                fontWeight: FontWeight.w600, letterSpacing: 0.4)),
        const SizedBox(height: 10),
        _buildOtpInputs(),

        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('New Password',
                style: TextStyle(color: palette.ink, fontSize: 12.5,
                    fontWeight: FontWeight.w600, letterSpacing: 0.4)),
            GestureDetector(
              onTap: _suggestPassphrase,
              child: Row(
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
        _buildTextField(
          controller: _newPassCtrl,
          focusNode: _newPassFocus,
          hint: 'Min 12 characters',
          icon: Icons.lock_outline_rounded,
          isPassword: true,
          onSubmit: (_) => _confirmReset(),
        ),

        const SizedBox(height: 24),

        _buildActionButton(
          label: 'Update Password',
          icon: Icons.verified_user_outlined,
          onTap: _confirmReset,
        ),
        
        const SizedBox(height: 16),
        Center(
          child: TextButton(
            onPressed: () => setState(() => _otpSent = false),
            child: Text('Change Email', style: TextStyle(color: palette.secondary, fontSize: 12)),
          ),
        ),
      ]),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String hint,
    required IconData icon,
    bool isPassword = false,
    TextInputType keyboardType = TextInputType.text,
    Function(String)? onSubmit,
  }) {
    return AnimatedBuilder(
      animation: focusNode,
      builder: (_, _) {
        final f = focusNode.hasFocus;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: f ? context.palette.surface : context.palette.field,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: f ? context.palette.brand.withAlpha((255 * 0.5).round()) : context.palette.line,
                width: f ? 1.5 : 1),
          ),
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            obscureText: isPassword,
            keyboardType: keyboardType,
            onSubmitted: onSubmit,
            style: TextStyle(color: context.palette.ink, fontSize: 14.5),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: context.palette.secondary, fontSize: 14),
              prefixIcon: Padding(
                padding: const EdgeInsets.only(left: 14, right: 10),
                child: Icon(icon, size: 18,
                    color: f ? context.palette.brand : context.palette.secondary),
              ),
              prefixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            ),
          ),
        );
      },
    );
  }

  Widget _buildActionButton({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      width: double.infinity, height: 52,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _loading ? null : onTap,
          borderRadius: BorderRadius.circular(14),
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [context.palette.action, context.palette.actionEnd]),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [BoxShadow(color: context.palette.brand.withAlpha((255 * 0.30).round()),
                  blurRadius: 16, offset: const Offset(0, 6))],
            ),
            child: Center(
              child: _loading
                  ? const SizedBox(width: 22, height: 22,
                      child: EqualizerBars(color: Colors.white, semanticsLabel: 'Processing request'))
                  : Row(mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, color: Colors.white, size: 18),
                        const SizedBox(width: 10),
                        Flexible(child: Text(label,
                            style: const TextStyle(color: Colors.white,
                                fontSize: 15, fontWeight: FontWeight.w600))),
                      ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSuccess() {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: palette.lowSurface),
        boxShadow: [BoxShadow(color: palette.low.withAlpha((255 * 0.08).round()),
            blurRadius: 24, offset: const Offset(0, 6))],
      ),
      child: Column(children: [
        const _AnimatedCheckmark(),
        const SizedBox(height: 24),
        Text('Password Updated!',
            style: TextStyle(color: palette.tone(const Color(0xFF1B5E20), palette.low), fontSize: 22,
                fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Text(
          'Your password for\n${_emailCtrl.text.trim()}\nhas been successfully updated.',
          textAlign: TextAlign.center,
          style: TextStyle(color: palette.secondary, fontSize: 14,
              height: 1.6),
        ),
        const SizedBox(height: 16),
        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity, height: 50,
          child: Material(
            color: palette.action,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              onTap: () => Navigator.pushReplacementNamed(context, '/login'),
              borderRadius: BorderRadius.circular(14),
              child: const Center(
                child: Text('Back to Login',
                    style: TextStyle(color: Colors.white, fontSize: 15,
                        fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _AnimatedCheckmark extends StatefulWidget {
  const _AnimatedCheckmark();

  @override
  State<_AnimatedCheckmark> createState() => _AnimatedCheckmarkState();
}

class _AnimatedCheckmarkState extends State<_AnimatedCheckmark>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _checkProgress;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      duration: const Duration(milliseconds: 1400),
      vsync: this,
    );
    _checkProgress = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _checkProgress,
      builder: (context, child) {
        return CustomPaint(
          size: const Size(90, 90),
          painter: _CheckmarkPainter(progress: _checkProgress.value, color: context.palette.low),
        );
      },
    );
  }
}

class _CheckmarkPainter extends CustomPainter {
  final double progress;
  final Color color;
  _CheckmarkPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    final circlePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0;

    final double circleProgress = (progress * 2.0).clamp(0.0, 1.0);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius - 2),
      -math.pi / 2,
      circleProgress * 2 * math.pi,
      false,
      circlePaint,
    );

    if (progress > 0.5) {
      final double checkProgress = ((progress - 0.5) / 0.5).clamp(0.0, 1.0);
      final checkPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.0
        ..strokeCap = StrokeCap.round;

      final path = Path();
      final start = Offset(size.width * 0.28, size.height * 0.5);
      final mid = Offset(size.width * 0.44, size.height * 0.66);
      final end = Offset(size.width * 0.72, size.height * 0.36);

      path.moveTo(start.dx, start.dy);
      
      if (checkProgress < 0.4) {
        final double t = checkProgress / 0.4;
        final currentX = start.dx + (mid.dx - start.dx) * t;
        final currentY = start.dy + (mid.dy - start.dy) * t;
        path.lineTo(currentX, currentY);
      } else {
        path.lineTo(mid.dx, mid.dy);
        final double t = (checkProgress - 0.4) / 0.6;
        final currentX = mid.dx + (end.dx - mid.dx) * t;
        final currentY = mid.dy + (end.dy - mid.dy) * t;
        path.lineTo(currentX, currentY);
      }
      canvas.drawPath(path, checkPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _CheckmarkPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color;
  }
}
