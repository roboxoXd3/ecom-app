import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../controllers/auth_controller.dart';
import '../../../../../core/theme/app_theme.dart';

/// Second step of sign-up / forgot password: enter the 6-digit code emailed to
/// [AuthController.email]. With [withNewPassword] it also asks for a new password.
class CodeStep extends StatefulWidget {
  const CodeStep({
    super.key,
    required this.title,
    required this.submitLabel,
    required this.onSubmit,
    required this.onResend,
    required this.onBack,
    this.withNewPassword = false,
    this.showBack = true,
  });

  final String title;
  final String submitLabel;
  final void Function(String newPassword, String confirmPassword) onSubmit;
  final VoidCallback onResend;
  final VoidCallback onBack;
  final bool withNewPassword;
  /// False when the screen's AppBar already has a back button.
  final bool showBack;

  @override
  State<CodeStep> createState() => _CodeStepState();
}

class _CodeStepState extends State<CodeStep> {
  final AuthController c = Get.find<AuthController>();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _newPassword.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  InputDecoration _decoration(BuildContext context, String label, IconData icon, {Widget? suffix}) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: AppTheme.getTextSecondary(context)),
      prefixIcon: Icon(icon, color: AppTheme.primaryColor),
      suffixIcon: suffix,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      filled: true,
      fillColor: AppTheme.getSurface(context),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.showBack) ...[
            IconButton(
              icon: Icon(Icons.arrow_back, color: AppTheme.getTextPrimary(context)),
              onPressed: widget.onBack,
            ),
            const SizedBox(height: 16),
          ],
          Text(
            widget.title,
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: AppTheme.getTextPrimary(context)),
          ),
          const SizedBox(height: 8),
          Obx(
            () => Text(
              'Enter the 6-digit code we sent to ${c.email.value.trim()}',
              style: TextStyle(fontSize: 15, color: AppTheme.getTextSecondary(context)),
            ),
          ),
          const SizedBox(height: 28),
          TextField(
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (v) => c.code.value = v,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 24, letterSpacing: 10, color: AppTheme.getTextPrimary(context)),
            decoration: _decoration(context, 'Verification code', Icons.pin_outlined).copyWith(counterText: ''),
          ),
          if (widget.withNewPassword) ...[
            const SizedBox(height: 16),
            TextField(
              controller: _newPassword,
              obscureText: _obscure,
              style: TextStyle(color: AppTheme.getTextPrimary(context)),
              decoration: _decoration(
                context,
                'New password (min ${AuthController.minPasswordLength} characters)',
                Icons.lock_outline,
                suffix: IconButton(
                  icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                      color: AppTheme.getTextSecondary(context)),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _confirmPassword,
              obscureText: _obscure,
              style: TextStyle(color: AppTheme.getTextPrimary(context)),
              decoration: _decoration(context, 'Confirm new password', Icons.lock_outline),
            ),
          ],
          const SizedBox(height: 28),
          Obx(
            () => ElevatedButton(
              onPressed: c.isLoading.value
                  ? null
                  : () => widget.onSubmit(_newPassword.text, _confirmPassword.text),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 56),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              child: c.isLoading.value
                  ? const SizedBox(
                      height: 20, width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(widget.submitLabel, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Obx(
              () => TextButton(
                onPressed: c.isLoading.value ? null : widget.onResend,
                style: TextButton.styleFrom(foregroundColor: AppTheme.primaryColor),
                child: const Text('Resend code', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
