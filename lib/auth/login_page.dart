import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/services/auth_service.dart';
import 'verify_otp_page.dart';
import 'view_login_page.dart';

enum _LoginMode { resident, viewOnly }

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage>
    with SingleTickerProviderStateMixin {
  _LoginMode _mode = _LoginMode.resident;
  bool _isLoading = false;
  bool _isFocused = false;

  final _phoneController = TextEditingController();
  final _focusNode = FocusNode();
  late final AnimationController _tabAnim;

  @override
  void initState() {
    super.initState();
    _tabAnim = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 250));
    _focusNode.addListener(
        () => setState(() => _isFocused = _focusNode.hasFocus));
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _focusNode.dispose();
    _tabAnim.dispose();
    super.dispose();
  }

  void _switchMode(_LoginMode mode) {
    if (_mode == mode) return;
    setState(() => _mode = mode);
    if (mode == _LoginMode.viewOnly) {
      _tabAnim.forward();
    } else {
      _tabAnim.reverse();
    }
  }

  Future<void> _onResidentNext() async {
    final digits = _phoneController.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 10) {
      _showSnack('Enter a valid 10-digit WhatsApp number');
      return;
    }
    final apiPhone = '91$digits';
    setState(() => _isLoading = true);
    try {
      final exists = await AuthService().checkPhone(apiPhone);
      await AuthService().sendOtp(apiPhone);
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VerifyOtpPage(
            phoneNumber: apiPhone,
            isSignUp: !exists,
          ),
        ),
      );
    } catch (e) {
      _showSnack(_parseError(e), isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onViewLoginTap() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ViewLoginPage()),
    );
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: isError ? Colors.redAccent : null,
    ));
  }

  String _parseError(Object e) {
    String msg = e.toString().replaceFirst('Exception: ', '');
    if (msg.startsWith('{')) {
      try {
        final decoded = jsonDecode(msg) as Map<String, dynamic>;
        msg = decoded['error']?.toString() ?? msg;
      } catch (_) {}
    }
    return msg;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final h = size.height;
    final w = size.width;
    final keyboardUp = MediaQuery.of(context).viewInsets.bottom > 0;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) SystemChannels.platform.invokeMethod('SystemNavigator.pop');
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF01102B),
        body: Stack(
          children: [
            // Background image
            Positioned.fill(
              child: Image.asset(
                'assets/loginbg.png',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    Container(color: const Color(0xFF01102B)),
              ),
            ),
            // Blur overlay when keyboard is up
            Positioned.fill(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.0, end: _isFocused ? 1.0 : 0.0),
                duration: const Duration(milliseconds: 300),
                builder: (_, val, __) => BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 8 * val, sigmaY: 8 * val),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Color.fromRGBO(1, 16, 43, 0.5 + 0.3 * val),
                          const Color(0xFF01102B),
                        ],
                        stops: const [0.0, 0.6, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: CustomScrollView(
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: w * 0.06),
                      child: Column(
                        children: [
                          SizedBox(height: keyboardUp ? h * 0.01 : h * 0.06),
                          // Logo
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            width: keyboardUp ? w * 0.25 : w * 0.45,
                            child: Image.asset(
                              'assets/wynkwash_logo_white.png',
                              errorBuilder: (_, __, ___) => const Icon(
                                  Icons.local_car_wash,
                                  color: Colors.white,
                                  size: 80),
                            ),
                          ),
                          if (!keyboardUp) ...[
                            SizedBox(height: h * 0.015),
                            Text(
                              'Community',
                              style: TextStyle(
                                color: Colors.white54,
                                fontSize: h * 0.018,
                                letterSpacing: 3,
                                fontWeight: FontWeight.w300,
                              ),
                            ),
                          ],
                          Expanded(
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 300),
                              alignment: _isFocused
                                  ? Alignment.center
                                  : Alignment.bottomCenter,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // Login mode toggle
                                  _LoginModeToggle(
                                    mode: _mode,
                                    onChanged: _switchMode,
                                    h: h,
                                  ),
                                  SizedBox(height: h * 0.035),
                                  // Content switches based on mode
                                  AnimatedSwitcher(
                                    duration:
                                        const Duration(milliseconds: 250),
                                    child: _mode == _LoginMode.resident
                                        ? _ResidentLoginForm(
                                            key: const ValueKey('resident'),
                                            controller: _phoneController,
                                            focusNode: _focusNode,
                                            isLoading: _isLoading,
                                            onNext: _onResidentNext,
                                            h: h,
                                          )
                                        : _ViewLoginButton(
                                            key: const ValueKey('view'),
                                            onTap: _onViewLoginTap,
                                            h: h,
                                          ),
                                  ),
                                  SizedBox(height: h * 0.04),
                                  Padding(
                                    padding:
                                        EdgeInsets.only(bottom: h * 0.025),
                                    child: Text(
                                      'By continuing, you agree to the T&C and Privacy Policy',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                          color: Colors.white38,
                                          fontSize: h * 0.013),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Login mode toggle pill ──────────────────────────────────────────────────

class _LoginModeToggle extends StatelessWidget {
  final _LoginMode mode;
  final ValueChanged<_LoginMode> onChanged;
  final double h;

  const _LoginModeToggle(
      {required this.mode, required this.onChanged, required this.h});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: h * 0.055,
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(20),
        borderRadius: BorderRadius.circular(h * 0.028),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        children: [
          _tab('Resident', _LoginMode.resident),
          _tab('Secretary / View', _LoginMode.viewOnly),
        ],
      ),
    );
  }

  Widget _tab(String label, _LoginMode tabMode) {
    final selected = mode == tabMode;
    return Expanded(
      child: GestureDetector(
        onTap: () => onChanged(tabMode),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(h * 0.025),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: selected ? const Color(0xFF01102B) : Colors.white70,
              fontWeight:
                  selected ? FontWeight.w700 : FontWeight.w400,
              fontSize: h * 0.016,
            ),
          ),
        ),
      ),
    );
  }
}

// ── Resident phone login form ───────────────────────────────────────────────

class _ResidentLoginForm extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isLoading;
  final VoidCallback onNext;
  final double h;

  const _ResidentLoginForm({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.isLoading,
    required this.onNext,
    required this.h,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Welcome',
          style: TextStyle(
            color: Colors.white,
            fontSize: h * 0.038,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.5,
          ),
        ),
        SizedBox(height: h * 0.008),
        Text(
          'Enter your WhatsApp number to continue',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, fontSize: h * 0.018),
        ),
        SizedBox(height: h * 0.04),
        // Phone field
        Container(
          height: h * 0.065,
          decoration: BoxDecoration(
            color: const Color(0xFF01102B).withAlpha(153),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white24),
          ),
          child: Row(
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: h * 0.02),
                child: Text(
                  '+91',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: h * 0.019,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(width: 1, height: h * 0.03, color: Colors.white24),
              SizedBox(width: h * 0.015),
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  keyboardType: TextInputType.number,
                  maxLength: 10,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                  cursorColor: Colors.white,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    hintText: 'Enter number',
                    hintStyle: TextStyle(color: Colors.white38),
                    counterText: '',
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    // Force override any system theme bleeding in
                    fillColor: Colors.transparent,
                    filled: true,
                  ),
                  onSubmitted: (_) => onNext(),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: h * 0.04),
        SizedBox(
          width: double.infinity,
          height: h * 0.065,
          child: ElevatedButton(
            onPressed: isLoading ? null : onNext,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2A4371),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(h * 0.032),
              ),
            ),
            child: isLoading
                ? SizedBox(
                    height: h * 0.03,
                    width: h * 0.03,
                    child: const CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2),
                  )
                : Text(
                    'Next',
                    style: TextStyle(
                        fontSize: h * 0.021, fontWeight: FontWeight.w800),
                  ),
          ),
        ),
      ],
    );
  }
}

// ── View-only login entry point ─────────────────────────────────────────────

class _ViewLoginButton extends StatelessWidget {
  final VoidCallback onTap;
  final double h;

  const _ViewLoginButton({super.key, required this.onTap, required this.h});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Apartment View Login',
          style: TextStyle(
            color: Colors.white,
            fontSize: h * 0.032,
            fontWeight: FontWeight.w900,
          ),
        ),
        SizedBox(height: h * 0.01),
        Text(
          'For security desk & watchmen use\ne.g. view_casagrandboom',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white54, fontSize: h * 0.016),
        ),
        SizedBox(height: h * 0.04),
        SizedBox(
          width: double.infinity,
          height: h * 0.065,
          child: ElevatedButton(
            onPressed: onTap,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2A4371),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(h * 0.032),
              ),
            ),
            child: Text(
              'Enter Login ID',
              style: TextStyle(
                  fontSize: h * 0.021, fontWeight: FontWeight.w800),
            ),
          ),
        ),
      ],
    );
  }
}
