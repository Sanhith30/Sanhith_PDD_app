import 'app_info.dart';
import 'package:flutter/material.dart';

import 'auth_card.dart';
import 'db/local_db.dart';
import 'db/session.dart';
import 'design.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    this.desktop = false,
    this.startOnSignUp = false,
  });
  final bool desktop;
  final bool startOnSignUp;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _form = GlobalKey<FormState>();

  late bool _isLogin = !widget.startOnSignUp;
  bool _isLoading = false;
  bool _obscurePass = true;
  bool _obscureConf = true;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  String? _validateName(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return 'Please enter your full name.';
    if (name.length < 2) return 'Name must be at least 2 characters.';
    return null;
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Please enter your email.';
    if (!RegExp(r'^[\w\.\-]+@gmail\.com$').hasMatch(email.toLowerCase())) {
      return 'Use a Gmail address ending in @gmail.com.';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    final password = value ?? '';
    if (password.isEmpty) return 'Please enter your password.';
    if (_isLogin) return null;
    if (password.runes.length < 12) {
      return 'Password must be at least 12 characters.';
    }
    if (password.contains(' ')) return 'Password cannot contain spaces.';
    if (!password.contains(RegExp(r'[A-Za-z]')) ||
        !password.contains(RegExp(r'[0-9]')) ||
        !password.contains(RegExp(r'[^A-Za-z0-9]'))) {
      return 'Password must contain letters, numbers, and a special character.';
    }
    return null;
  }

  String? _validateConfirmation(String? value) {
    if (value == null || value.isEmpty) return 'Please confirm your password.';
    if (value != _passwordController.text) {
      return 'Passwords do not match. Please re-enter.';
    }
    return null;
  }

  Future<void> _submitAuth() async {
    if (_isLoading || !_form.currentState!.validate()) return;
    final email = _emailController.text.trim();
    final password = widget.desktop
        ? _passwordController.text
        : _passwordController.text.trim();
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final clinician = _isLogin
          ? await LocalDb.instance.signIn(email, password)
          : await LocalDb.instance.signUp(
              _nameController.text.trim(),
              email,
              password,
            );
      if (!mounted) return;
      if (clinician == null) {
        setState(
          () => _error = _isLogin
              ? 'Incorrect email or password.'
              : 'An account already exists for that email or there was a server error.',
        );
        return;
      }
      await Session.instance.set(clinician, server: LocalDb.baseUrl);
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, '/dashboard');
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _toggle() {
    SentryMotion.select(context);
    FocusScope.of(context).unfocus();
    if (widget.startOnSignUp) {
      Navigator.pushReplacementNamed(context, '/login');
      return;
    }
    _form.currentState!.reset();
    _nameController.clear();
    _emailController.clear();
    _passwordController.clear();
    _confirmController.clear();
    setState(() {
      _error = null;
      _isLogin = !_isLogin;
      _obscurePass = _obscureConf = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final compact = MediaQuery.sizeOf(context).width < 780;
    return AuthCard(
      signingIn: _isLogin,
      onSwitch: _isLoading ? null : _toggle,
      form: AutofillGroup(
        child: Form(
          key: _form,
          onChanged: () {
            if (_error != null) setState(() => _error = null);
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Saveetha Oral Sentry',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  color: palette.brand,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Semantics(
                header: true,
                child: Text(
                  _isLogin ? 'Clinician sign-in' : 'Clinician registration',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: compact ? 25 : 32,
                    height: 1.2,
                    letterSpacing: -.8,
                    color: palette.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              SizedBox(height: compact ? 24 : 32),
              if (!_isLogin) ...[
                _field(
                  'Full name',
                  _nameController,
                  Icons.person_outline_rounded,
                  AutofillHints.name,
                  _validateName,
                ),
                const SizedBox(height: 14),
              ],
              _field(
                'Gmail address',
                _emailController,
                Icons.mail_outline_rounded,
                AutofillHints.email,
                _validateEmail,
              ),
              const SizedBox(height: 14),
              _field(
                'Password',
                _passwordController,
                Icons.lock_outline_rounded,
                _isLogin ? AutofillHints.password : AutofillHints.newPassword,
                _validatePassword,
                hidden: _obscurePass,
                toggle: () => setState(() => _obscurePass = !_obscurePass),
              ),
              if (_isLogin) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _isLoading
                      ? null
                      : () => Navigator.pushNamed(context, '/forgot_password'),
                  style: TextButton.styleFrom(foregroundColor: palette.brand),
                  child: const Text('Forgot password?'),
                ),
              ] else ...[
                const SizedBox(height: 14),
                _field(
                  'Confirm password',
                  _confirmController,
                  Icons.lock_outline_rounded,
                  AutofillHints.newPassword,
                  _validateConfirmation,
                  hidden: _obscureConf,
                  toggle: () => setState(() => _obscureConf = !_obscureConf),
                ),
              ],
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: palette.high),
                    ),
                  ),
                ),
              SizedBox(height: _isLogin ? 12 : 26),
              PressSurface(
                child: FilledButton(
                  onPressed: _isLoading ? null : _submitAuth,
                  style: FilledButton.styleFrom(
                    minimumSize: Size(compact ? 182 : 212, 52),
                    backgroundColor: palette.action,
                    disabledBackgroundColor: palette.actionDeep,
                    foregroundColor: Colors.white,
                    shape: const RoundedRectangleBorder(
                      borderRadius: Sentry.radius,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: _isLoading
                      ? const SizedBox.square(
                          dimension: 20,
                          child: EqualizerBars(
                            color: Colors.white,
                            semanticsLabel: 'Checking account',
                          ),
                        )
                      : Text(
                          _isLogin ? 'Sign in' : 'Create account',
                          textAlign: TextAlign.center,
                        ),
                ),
              ),
              const SizedBox(height: 4),
              const PolicyLinks(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController controller,
    IconData icon,
    String hint,
    FormFieldValidator<String> validate, {
    bool hidden = false,
    VoidCallback? toggle,
  }) {
    final last =
        controller == (_isLogin ? _passwordController : _confirmController);
    const border = OutlineInputBorder(
      borderRadius: Sentry.radius,
      borderSide: BorderSide.none,
    );
    return TextFormField(
      key: ValueKey(controller),
      controller: controller,
      autofillHints: [hint],
      validator: validate,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      obscureText: hidden,
      enabled: !_isLoading,
      autocorrect: toggle == null,
      enableSuggestions: toggle == null,
      keyboardType: controller == _emailController
          ? TextInputType.emailAddress
          : TextInputType.text,
      textCapitalization: controller == _nameController
          ? TextCapitalization.words
          : TextCapitalization.none,
      textInputAction: last ? TextInputAction.done : TextInputAction.next,
      onFieldSubmitted: last ? (_) => _submitAuth() : null,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: context.palette.field,
        labelStyle: TextStyle(color: context.palette.secondary, fontSize: 15),
        prefixIcon: Icon(icon, size: 20),
        prefixIconColor: context.palette.secondary,
        suffixIconColor: context.palette.secondary,
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: context.palette.brand, width: 1.5),
        ),
        errorBorder: border.copyWith(
          borderSide: BorderSide(color: context.palette.high),
        ),
        focusedErrorBorder: border.copyWith(
          borderSide: BorderSide(color: context.palette.high, width: 1.5),
        ),
        errorMaxLines: 5,
        suffixIcon: toggle == null
            ? null
            : IconButton(
                tooltip: hidden ? 'Show password' : 'Hide password',
                onPressed: _isLoading ? null : toggle,
                icon: Icon(
                  hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 20,
                ),
              ),
      ),
    );
  }
}
