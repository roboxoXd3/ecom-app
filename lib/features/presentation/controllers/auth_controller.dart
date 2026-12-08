import 'package:dio/dio.dart';
import 'package:get/get.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/utils/snackbar_utils.dart';
import '../screens/home/home_screen.dart';
import 'product_controller.dart';

/// Email + password auth against the Django API.
/// Email codes are used only to verify the address at sign-up and to reset a
/// forgotten password — a normal sign-in never sends an email.
class AuthController extends GetxController {
  final _api = ApiClient.instance;

  final RxString fullName = ''.obs;
  final RxString email = ''.obs;
  final RxString password = ''.obs;
  final RxString confirmPassword = ''.obs;
  final RxBool isLoading = false.obs;
  final RxBool isPasswordVisible = false.obs;
  final RxBool isConfirmPasswordVisible = false.obs;
  final RxString userName = ''.obs;
  final RxString userEmail = ''.obs;

  // Sign-up step 2 / forgot-password step 2 (a 6-digit code was emailed)
  final RxBool signupCodeSent = false.obs;
  final RxBool resetCodeSent = false.obs;
  final RxString code = ''.obs;

  static const int minPasswordLength = 8;

  void togglePasswordVisibility() => isPasswordVisible.toggle();

  void resetSignupState() {
    signupCodeSent.value = false;
    code.value = '';
  }

  void resetForgotState() {
    resetCodeSent.value = false;
    code.value = '';
  }

  // ---------------------------------------------------------------------------
  // Sign-up step 1 — POST /api/users/signup/
  // Django checks the details and emails a 6-digit code; the account is only
  // created once the code is verified (step 2).
  // ---------------------------------------------------------------------------
  Future<void> register() async {
    if (fullName.value.trim().isEmpty ||
        email.value.trim().isEmpty ||
        password.value.isEmpty ||
        confirmPassword.value.isEmpty) {
      SnackbarUtils.showError('Please fill in all fields');
      return;
    }
    if (!GetUtils.isEmail(email.value.trim())) {
      SnackbarUtils.showError('Please enter a valid email address');
      return;
    }
    if (password.value.length < minPasswordLength) {
      SnackbarUtils.showError('Password must be at least $minPasswordLength characters long');
      return;
    }
    if (password.value != confirmPassword.value) {
      SnackbarUtils.showError('Passwords do not match');
      return;
    }

    try {
      isLoading.value = true;
      await _api.post(
        '/users/signup/',
        data: {
          'email': email.value.trim(),
          'password': password.value,
          'full_name': fullName.value.trim(),
        },
      );
      code.value = '';
      signupCodeSent.value = true;
      SnackbarUtils.showSuccess('We sent a 6-digit code to ${email.value.trim()}');
    } on DioException catch (e) {
      SnackbarUtils.showError(_extractErrorMessage(e, fallback: 'Registration failed'));
    } catch (e) {
      SnackbarUtils.showError('Registration failed. Please try again.');
    } finally {
      isLoading.value = false;
    }
  }

  // ---------------------------------------------------------------------------
  // Sign-up step 2 — POST /api/users/signup/verify/  (creates account + signs in)
  // ---------------------------------------------------------------------------
  Future<void> verifySignup() async {
    if (code.value.trim().length < 4) {
      SnackbarUtils.showError('Please enter the code from your email');
      return;
    }
    try {
      isLoading.value = true;
      final response = await _api.post(
        '/users/signup/verify/',
        data: {'email': email.value.trim(), 'code': code.value.trim()},
      );
      final ok = await _completeSignIn(
        response.data as Map<String, dynamic>,
        fallbackName: fullName.value.trim(),
      );
      if (!ok) return;
      resetSignupState();
      fullName.value = '';
      confirmPassword.value = '';
      SnackbarUtils.showSuccess('Account created — welcome!');
      Get.offAll(() => const HomeScreen());
    } on DioException catch (e) {
      SnackbarUtils.showError(_extractErrorMessage(e, fallback: 'The code is incorrect or expired'));
    } catch (e) {
      SnackbarUtils.showError('Something went wrong. Please try again.');
    } finally {
      isLoading.value = false;
    }
  }

  // ---------------------------------------------------------------------------
  // Login — POST /api/users/login/  (email + password, no email code)
  // Backend returns tokens at the top level:
  //   { message, user, access_token, refresh_token, token_type, expires_* }
  // ---------------------------------------------------------------------------
  Future<void> login() async {
    if (email.value.isEmpty || password.value.isEmpty) {
      SnackbarUtils.showError('Please fill in all fields');
      return;
    }
    if (!GetUtils.isEmail(email.value.trim())) {
      SnackbarUtils.showError('Please enter a valid email address');
      return;
    }

    try {
      isLoading.value = true;
      final response = await _api.post(
        '/users/login/',
        data: {'email': email.value.trim(), 'password': password.value},
      );
      final ok = await _completeSignIn(response.data as Map<String, dynamic>);
      if (!ok) return;
      SnackbarUtils.showSuccess('Welcome back! Login successful');
      Get.offAll(() => const HomeScreen());
    } on DioException catch (e) {
      SnackbarUtils.showError(_extractErrorMessage(e, fallback: 'Login failed'));
    } catch (e) {
      SnackbarUtils.showError('Something went wrong. Please try again or contact support.');
    } finally {
      isLoading.value = false;
    }
  }

  /// Save the tokens + user from a login / sign-up response. False if no token.
  Future<bool> _completeSignIn(Map<String, dynamic> data, {String? fallbackName}) async {
    // Older backends nested the tokens under `session`; accept both shapes.
    final session = _normalizeSession(data['session'] ?? data);
    final accessToken = session['access_token'] as String?;
    final refreshToken = session['refresh_token'] as String?;
    if (accessToken == null || accessToken.isEmpty) {
      SnackbarUtils.showError('Sign-in failed — no access token received.');
      return false;
    }

    final userData = data['user'] as Map<String, dynamic>? ?? {};
    final userId = userData['id']?.toString() ?? '';
    final userEmailStr = userData['email']?.toString() ?? email.value.trim();
    final nameFromServer = userData['full_name']?.toString() ?? '';
    final name = (fallbackName != null && fallbackName.isNotEmpty) ? fallbackName : nameFromServer;

    await AuthService.saveSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      userId: userId,
      email: userEmailStr,
      fullName: name.isNotEmpty ? name : null,
    );

    updateUserData();
    password.value = '';

    // Reload wishlist now that the user is authenticated
    try {
      Get.find<ProductController>().loadWishlist();
    } catch (_) {}
    return true;
  }

  // ---------------------------------------------------------------------------
  // Logout — POST /api/users/logout/ with the refresh token (revoked server-side)
  // ---------------------------------------------------------------------------
  Future<void> logout() async {
    try {
      isLoading.value = true;
      final refresh = AuthService.getRefreshToken();
      try {
        await _api.post('/users/logout/', data: {
          if (refresh != null && refresh.isNotEmpty) 'refresh': refresh,
        });
      } catch (_) {}

      await AuthService.clearSession();

      fullName.value = '';
      email.value = '';
      password.value = '';
      confirmPassword.value = '';
      userName.value = '';
      userEmail.value = '';
      resetSignupState();
      resetForgotState();
    } catch (e) {
      SnackbarUtils.showError('Logout failed: ${e.toString()}');
      rethrow;
    } finally {
      isLoading.value = false;
    }
  }

  bool isLoggedIn() => AuthService.isAuthenticated();

  // ---------------------------------------------------------------------------
  // Forgot password step 1 — POST /api/users/password/reset/  (emails a code)
  // ---------------------------------------------------------------------------
  Future<void> forgotPassword(String emailAddress) async {
    final addr = emailAddress.trim();
    if (addr.isEmpty) {
      SnackbarUtils.showError('Please enter your email address');
      return;
    }
    if (!GetUtils.isEmail(addr)) {
      SnackbarUtils.showError('Please enter a valid email address');
      return;
    }

    try {
      isLoading.value = true;
      await _api.post('/users/password/reset/', data: {'email': addr});
      email.value = addr;
      code.value = '';
      resetCodeSent.value = true;
      SnackbarUtils.showSuccess('If an account exists, we sent a 6-digit code to $addr');
    } on DioException catch (e) {
      SnackbarUtils.showError(_extractErrorMessage(e, fallback: 'Failed to send the code'));
    } catch (e) {
      SnackbarUtils.showError('Failed to send the code. Please try again.');
    } finally {
      isLoading.value = false;
    }
  }

  // ---------------------------------------------------------------------------
  // Forgot password step 2 — POST /api/users/password/reset/confirm/
  // ---------------------------------------------------------------------------
  Future<void> resetPassword(String newPassword, String confirmNewPassword) async {
    if (code.value.trim().length < 4) {
      SnackbarUtils.showError('Please enter the code from your email');
      return;
    }
    if (newPassword.length < minPasswordLength) {
      SnackbarUtils.showError('Password must be at least $minPasswordLength characters long');
      return;
    }
    if (newPassword != confirmNewPassword) {
      SnackbarUtils.showError('Passwords do not match');
      return;
    }

    try {
      isLoading.value = true;
      await _api.post('/users/password/reset/confirm/', data: {
        'email': email.value.trim(),
        'code': code.value.trim(),
        'password': newPassword,
      });
      resetForgotState();
      Get.back();
      SnackbarUtils.showSuccess('Password updated. Please sign in with your new password.');
    } on DioException catch (e) {
      SnackbarUtils.showError(_extractErrorMessage(e, fallback: 'Could not reset the password'));
    } catch (e) {
      SnackbarUtils.showError('Could not reset the password. Please try again.');
    } finally {
      isLoading.value = false;
    }
  }

  // ---------------------------------------------------------------------------
  // Change password (signed in) — POST /api/users/password/change/
  // ---------------------------------------------------------------------------
  Future<bool> updatePassword(String currentPassword, String newPassword) async {
    try {
      isLoading.value = true;
      await _api.post('/users/password/change/', data: {
        'current_password': currentPassword,
        'password': newPassword,
      });
      SnackbarUtils.showSuccess('Password updated successfully');
      return true;
    } on DioException catch (e) {
      SnackbarUtils.showError(_extractErrorMessage(e, fallback: 'Failed to update password'));
      return false;
    } catch (e) {
      SnackbarUtils.showError('Failed to update password. Please try again.');
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  // ---------------------------------------------------------------------------
  // Update local observable state from stored session
  // ---------------------------------------------------------------------------
  void updateUserData() {
    if (AuthService.isAuthenticated()) {
      userEmail.value = AuthService.getUserEmail() ?? '';
      userName.value = AuthService.getUserName();
    } else {
      userEmail.value = '';
      userName.value = '';
    }
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  Map<String, dynamic> _normalizeSession(dynamic raw) {
    if (raw is Map) return Map<String, dynamic>.from(raw);

    if (raw is List) {
      final map = <String, dynamic>{};
      for (final entry in raw) {
        if (entry is List && entry.length >= 2) {
          map[entry[0].toString()] = entry[1];
        }
      }
      return map;
    }

    return {};
  }

  String _extractErrorMessage(DioException e, {required String fallback}) {
    if (e.response?.data != null) {
      try {
        final apiError = ApiException.fromResponse(
          e.response!.data,
          statusCode: e.response!.statusCode,
        );
        if (apiError.message.isNotEmpty &&
            apiError.message != 'An error occurred') {
          return apiError.message;
        }
      } catch (_) {}
    }

    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return 'Connection timed out. Please check your internet connection.';
    }
    if (e.type == DioExceptionType.connectionError) {
      return 'No internet connection. Please try again.';
    }

    return fallback;
  }

  @override
  void onInit() {
    super.onInit();
    updateUserData();
  }
}
