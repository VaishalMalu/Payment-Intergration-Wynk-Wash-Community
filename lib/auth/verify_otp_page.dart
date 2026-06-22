import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/services/auth_service.dart';

class VerifyOtpPage extends StatefulWidget {
  final String phoneNumber;
  final bool isSignUp;

  const VerifyOtpPage(
      {super.key, required this.phoneNumber, this.isSignUp = false});

  @override
  State<VerifyOtpPage> createState() => _VerifyOtpPageState();
}

class _VerifyOtpPageState extends State<VerifyOtpPage> {
  final List<TextEditingController> _controllers =
      List.generate(6, (_) => TextEditingController());
  bool _isLoading = false;
  int _failedAttempts = 0;
  bool _isLocked = false;
  int _resendCountdown = 30;
  Timer? _resendTimer;

  @override
  void initState() {
    super.initState();
    _startResendTimer();
  }

  void _startResendTimer() {
    _resendCountdown = 30;
    _resendTimer?.cancel();
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_resendCountdown == 0) {
        t.cancel();
      } else {
        if (mounted) setState(() => _resendCountdown--);
      }
    });
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _verify() async {
    if (_isLoading || _isLocked) return;
    final otp = _controllers.map((c) => c.text).join();
    if (otp.length < 6) {
      _showSnack('Please enter the complete 6-digit OTP');
      return;
    }
    setState(() => _isLoading = true);
    try {
      await AuthService().verifyOtp(widget.phoneNumber, otp,
          isSignUp: widget.isSignUp);
      if (mounted) {
        // Force router to rebuild by replacing entire stack
        Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false);
      }
    } catch (e) {
      if (!mounted) return;
      _failedAttempts++;
      if (_failedAttempts >= 5) {
        setState(() => _isLocked = true);
        _showSnack('Too many attempts. Try again in 15 minutes.',
            isError: true);
        Timer(const Duration(minutes: 15), () {
          if (mounted) {
            setState(() {
            _isLocked = false;
            _failedAttempts = 0;
          });
          }
        });
      } else {
        String msg = e.toString().replaceFirst('Exception: ', '');
        if (msg.startsWith('{')) {
          try {
            msg = (jsonDecode(msg) as Map)['error']?.toString() ?? msg;
          } catch (_) {}
        }
        _showSnack('Invalid OTP: $msg. ${5 - _failedAttempts} attempts left.',
            isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: isError ? Colors.redAccent : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF000814)),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: [
              const SizedBox(height: 20),
              const Text('Verify Code',
                  style: TextStyle(
                      fontSize: 28, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Text(
                'Enter the code sent to\n${widget.phoneNumber}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey, height: 1.5),
              ),
              const SizedBox(height: 50),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: List.generate(6, (i) => _otpBox(context, i)),
              ),
              const SizedBox(height: 40),
              const Text("Didn't receive OTP?",
                  style: TextStyle(color: Colors.grey)),
              TextButton(
                onPressed: (_isLoading || _resendCountdown > 0 || _isLocked)
                    ? null
                    : () async {
                        setState(() => _isLoading = true);
                        try {
                          await AuthService().sendOtp(widget.phoneNumber);
                          _startResendTimer();
                          _showSnack('OTP resent');
                        } catch (e) {
                          _showSnack(e.toString(), isError: true);
                        } finally {
                          if (mounted) setState(() => _isLoading = false);
                        }
                      },
                child: Text(
                  _resendCountdown > 0
                      ? 'Resend in ${_resendCountdown}s'
                      : 'Resend Code',
                  style: TextStyle(
                    color: _resendCountdown > 0
                        ? Colors.grey
                        : const Color(0xFF1D3557),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 30),
              SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton(
                  onPressed: (_isLoading || _isLocked) ? null : _verify,
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        _isLocked ? Colors.grey : const Color(0xFF000814),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30)),
                    elevation: 0,
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : Text(
                          _isLocked ? 'Locked' : 'Verify OTP',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold),
                        ),
                ),
              ),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _otpBox(BuildContext context, int index) {
    return SizedBox(
      height: 60,
      width: 42,
      child: TextField(
        controller: _controllers[index],
        autofocus: index == 0,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        maxLength: 1,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: (v) {
          if (v.length == 1 && index < 5) FocusScope.of(context).nextFocus();
          if (v.isEmpty && index > 0) FocusScope.of(context).previousFocus();
          if (v.length == 1 && index == 5) _verify();
        },
        decoration: InputDecoration(
          counterText: '',
          filled: true,
          fillColor: const Color(0xFFFAFAFA),
          contentPadding: EdgeInsets.zero,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.shade200),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.blue),
          ),
        ),
      ),
    );
  }
}
