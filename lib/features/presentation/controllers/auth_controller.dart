import 'package:dio/dio.dart';
import 'package:get/get.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/utils/snackbar_utils.dart';
import '../screens/home/home_screen.dart';
import 'product_controller.dart';

/// Email one-time-code authentication against the BeSmart Django API.
///
///   1. POST /api/users/request-otp/  { email, purpose }
///   2. POST /api/users/verify-otp/   { email, code } -> access_token / refresh_token
///
/// Sign-up and sign-in are the same flow; sign-up also saves the full name.
/// There are no passwords (and so no forgot/change-password).
class AuthController extends GetxController {
  final _api = ApiClient.instance;

  final RxString fullName = ''.obs;
  final RxString email = ''.obs;
  final RxString code = ''.obs;
  final RxBool codeSent = false.obs;
  final RxBool isLoading = false.obs;
  final RxString userName = ''.obs;
  final RxString userEmail = ''.obs;

  /// Call when an auth screen opens so a code sent from the other screen
  /// doesn't leave this one on the code step.
  void resetOtpState() {
    codeSent.value = false;
    code.value = '';
  }

  // ---------------------------------------------------------------------------
  // Step 1 — send a one-time code to the email
  // ---------------------------------------------------------------------------
  Future<void> sendCode({bool isSignup = false}) async {
    final addr = email.value.trim();
    if (isSignup && fullName.value.trim().isEmpty) {
      SnackbarUtils.showError('Please enter your full name');
      return;
    }
    if (addr.isEmpty || !GetUtils.isEmail(addr)) {
      SnackbarUtils.showError('Please enter a valid email address');
      return;
    }

    try {
      isLoading.value = true;
      await _api.post(
        '/users/request-otp/',
        data: {'email': addr, 'purpose': isSignup ? 'signup' : 'login'},
      );
      codeSent.value = true;
      code.value = '';
      SnackbarUtils.showSuccess('We sent a verification code to $addr');
    } on DioException catch (e) {
      SnackbarUtils.showError(
        _extractErrorMessage(e, fallback: 'Could not send the code'),
      );
    } catch (_) {
      SnackbarUtils.showError('Could not send the code. Please try again.');
    } finally {
      isLoading.value = false;
    }
  }

  // ---------------------------------------------------------------------------
  // Step 2 — verify the code and store the session
  // ---------------------------------------------------------------------------
  Future<void> verifyCode({bool isSignup = false}) async {
    final addr = email.value.trim();
    final otp = code.value.trim();
    if (otp.length < 4) {
      SnackbarUtils.showError('Please enter the code from your email');
      return;
    }

    try {
      isLoading.value = true;

      final response = await _api.post(
        '/users/verify-otp/',
        data: {'email': addr, 'code': otp},
      );
      final data = Map<String, dynamic>.from(response.data as Map);
      final accessToken = data['access_token'] as String?;
      final refreshToken = data['refresh_token'] as String?;
      if (accessToken == null || accessToken.isEmpty) {
        SnackbarUtils.showError('Sign-in failed — no access token received.');
        return;
      }

      final user = Map<String, dynamic>.from((data['user'] as Map?) ?? {});
      final userId = user['id']?.toString() ?? '';
      final userEmailStr = user['email']?.toString() ?? addr;
      final enteredName = fullName.value.trim();

      await AuthService.saveSession(
        accessToken: accessToken,
        refreshToken: refreshToken,
        userId: userId,
        email: userEmailStr,
        fullName: isSignup && enteredName.isNotEmpty ? enteredName : null,
        userMetadata: null,
      );

      // Sign-up: save the name to the profile. Sign-in: load the saved name.
      String? displayName = isSignup && enteredName.isNotEmpty ? enteredName : null;
      try {
        if (displayName != null) {
          await _api.patch('/users/profile/', data: {'full_name': displayName});
        } else {
          final me = await _api.get('/users/me/');
          final profile = (me.data as Map?)?['profile'];
          final saved = profile is Map ? profile['full_name']?.toString() : null;
          if (saved != null && saved.isNotEmpty) displayName = saved;
        }
      } catch (_) {
        // Non-fatal: the session is valid even if the profile call fails.
      }
      if (displayName != null) {
        await AuthService.saveSession(
          accessToken: accessToken,
          refreshToken: refreshToken,
          userId: userId,
          email: userEmailStr,
          fullName: displayName,
          userMetadata: {'full_name': displayName},
        );
      }

      updateUserData();
      code.value = '';
      codeSent.value = false;
      fullName.value = '';

      try {
        Get.find<ProductController>().loadWishlist();
      } catch (_) {}

      SnackbarUtils.showSuccess(isSignup ? 'Welcome to Be Smart!' : 'Welcome back!');
      Get.offAll(() => const HomeScreen());
    } on DioException catch (e) {
      SnackbarUtils.showError(
        _extractErrorMessage(e, fallback: 'The code is incorrect or expired'),
      );
    } catch (_) {
      SnackbarUtils.showError(
        'Something went wrong. Please try again or contact support.',
      );
    } finally {
      isLoading.value = false;
    }
  }

  // ---------------------------------------------------------------------------
  // Logout — revoke the refresh token server-side, then clear local session
  // ---------------------------------------------------------------------------
  Future<void> logout() async {
    try {
      isLoading.value = true;
      final refresh = AuthService.getRefreshToken();
      if (refresh != null && refresh.isNotEmpty) {
        try {
          await _api.post('/users/jwt/blacklist/', data: {'refresh': refresh});
        } catch (_) {}
      }
      await AuthService.clearSession();
      fullName.value = '';
      email.value = '';
      code.value = '';
      codeSent.value = false;
      userName.value = '';
      userEmail.value = '';
    } catch (e) {
      SnackbarUtils.showError('Logout failed: ${e.toString()}');
      rethrow;
    } finally {
      isLoading.value = false;
    }
  }

  bool isLoggedIn() => AuthService.isAuthenticated();

  void updateUserData() {
    if (AuthService.isAuthenticated()) {
      userEmail.value = AuthService.getUserEmail() ?? '';
      userName.value = AuthService.getUserName();
    } else {
      userEmail.value = '';
      userName.value = '';
    }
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
