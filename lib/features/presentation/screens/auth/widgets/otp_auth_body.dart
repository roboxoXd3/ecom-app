import 'package:animate_do/animate_do.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../controllers/auth_controller.dart';

/// Shared two-step email-OTP body for the login and register screens.
class OtpAuthBody extends StatelessWidget {
  const OtpAuthBody({super.key, required this.isSignup});

  final bool isSignup;

  InputDecoration _decoration(BuildContext context, String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: AppTheme.getTextSecondary(context)),
      prefixIcon: Icon(icon, color: AppTheme.primaryColor),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppTheme.getBorder(context)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppTheme.getBorder(context)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppTheme.primaryColor, width: 2),
      ),
      filled: true,
      fillColor: AppTheme.getSurface(context),
    );
  }

  Widget _button(AuthController c, String label, VoidCallback onPressed) {
    return Obx(
      () => ElevatedButton(
        onPressed: c.isLoading.value ? null : onPressed,
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(double.infinity, 50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: c.isLoading.value
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : Text(label, style: const TextStyle(fontSize: 16)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Get.find<AuthController>();
    return Obx(() {
      if (!c.codeSent.value) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isSignup) ...[
              FadeInDown(
                delay: const Duration(milliseconds: 300),
                duration: const Duration(milliseconds: 500),
                child: TextField(
                  key: const Key('otp_full_name'),
                  onChanged: (v) => c.fullName.value = v,
                  textCapitalization: TextCapitalization.words,
                  style: TextStyle(color: AppTheme.getTextPrimary(context)),
                  decoration: _decoration(context, 'Full Name', Icons.person_outline),
                ),
              ),
              const SizedBox(height: 16),
            ],
            FadeInDown(
              delay: const Duration(milliseconds: 400),
              duration: const Duration(milliseconds: 500),
              child: TextField(
                key: const Key('otp_email'),
                onChanged: (v) => c.email.value = v,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                style: TextStyle(color: AppTheme.getTextPrimary(context)),
                decoration: _decoration(context, 'Email', Icons.email_outlined),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'No password needed — we\'ll email you a one-time code.',
              style: TextStyle(fontSize: 13, color: AppTheme.getTextSecondary(context)),
            ),
            SizedBox(height: MediaQuery.of(context).size.height * 0.08),
            FadeInUp(
              duration: const Duration(milliseconds: 500),
              child: _button(c, 'Send verification code', () => c.sendCode(isSignup: isSignup)),
            ),
          ],
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Enter the code we sent to ${c.email.value.trim()}',
            style: TextStyle(fontSize: 14, color: AppTheme.getTextSecondary(context)),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('otp_code'),
            autofocus: true,
            onChanged: (v) => c.code.value = v,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 24,
              letterSpacing: 8,
              color: AppTheme.getTextPrimary(context),
            ),
            decoration: _decoration(context, 'Verification code', Icons.pin_outlined),
          ),
          const SizedBox(height: 24),
          _button(
            c,
            isSignup ? 'Verify & create account' : 'Verify & sign in',
            () => c.verifyCode(isSignup: isSignup),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: c.isLoading.value ? null : c.resetOtpState,
                child: const Text('Change email'),
              ),
              TextButton(
                onPressed: c.isLoading.value ? null : () => c.sendCode(isSignup: isSignup),
                child: const Text('Resend code'),
              ),
            ],
          ),
        ],
      );
    });
  }
}
