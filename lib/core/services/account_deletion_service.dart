import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../network/api_client.dart';
import 'auth_service.dart';

/// Result class for account deletion operations
class DeleteAccountResult {
  final bool success;
  final String message;
  final String? errorCode;
  final bool isVendor;

  DeleteAccountResult({
    required this.success,
    required this.message,
    this.errorCode,
    this.isVendor = false,
  });

  factory DeleteAccountResult.fromJson(Map<String, dynamic> json) {
    return DeleteAccountResult(
      success: json['success'] ?? false,
      message: json['message'] ?? '',
      errorCode: json['error'],
      isVendor: json['isVendor'] ?? false,
    );
  }
}

/// Service class for handling account deletion operations
/// Implements Google Play Store compliant account deletion
class AccountDeletionService {
  static final _api = ApiClient.instance;

  static Map<String, dynamic>? _errorBody(Object e) {
    if (e is DioException && e.response?.data is Map) {
      return Map<String, dynamic>.from(e.response!.data as Map);
    }
    return null;
  }

  /// GET /api/users/account/deletion-eligibility/
  static Future<DeleteAccountResult> checkDeletionEligibility() async {
    try {
      if (!AuthService.isAuthenticated()) {
        return DeleteAccountResult(
          success: false,
          message: 'User not authenticated. Please log in to continue.',
          errorCode: 'not_authenticated',
        );
      }
      final response = await _api.get('/users/account/deletion-eligibility/');
      final data = Map<String, dynamic>.from(response.data as Map);
      if (data['eligible'] != true) {
        return DeleteAccountResult(
          success: false,
          message: data['message']?.toString() ??
              'Cannot delete account while you have an active vendor account. '
              'Please contact support to close your vendor account first.',
          errorCode: data['error_code']?.toString() ?? 'not_eligible',
          isVendor: data['is_vendor'] == true,
        );
      }
      return DeleteAccountResult(
        success: true,
        message: data['message']?.toString() ?? 'Your account is eligible for deletion.',
      );
    } catch (e) {
      debugPrint('Error checking deletion eligibility: $e');
      return DeleteAccountResult(
        success: false,
        message: 'An unexpected error occurred while checking account eligibility.',
        errorCode: 'unknown_error',
      );
    }
  }

  /// POST /api/users/account/delete/ { password }
  static Future<DeleteAccountResult> deleteAccount(String password) async {
    try {
      if (!AuthService.isAuthenticated()) {
        return DeleteAccountResult(
          success: false,
          message: 'User not authenticated. Please log in to continue.',
          errorCode: 'not_authenticated',
        );
      }
      final response = await _api.post('/users/account/delete/', data: {'password': password});
      final data = Map<String, dynamic>.from(response.data as Map);
      if (data['success'] == true) {
        await AuthService.clearSession();
        return DeleteAccountResult(
          success: true,
          message: data['message']?.toString() ??
              'Your account has been successfully deleted. '
              'All personal information has been removed.',
        );
      }
      return DeleteAccountResult(
        success: false,
        message: data['message']?.toString() ?? 'Account deletion failed',
        errorCode: data['error']?.toString() ?? 'deletion_failed',
        isVendor: data['error'] == 'vendor_active',
      );
    } catch (e) {
      final body = _errorBody(e);
      if (body != null) {
        return DeleteAccountResult(
          success: false,
          message: body['error'] == 'invalid_password'
              ? 'Incorrect password. Please try again.'
              : body['message']?.toString() ?? 'Account deletion failed',
          errorCode: body['error']?.toString() ?? 'deletion_failed',
          isVendor: body['error'] == 'vendor_active',
        );
      }
      debugPrint('Error during account deletion: $e');
      return DeleteAccountResult(
        success: false,
        message: 'An unexpected error occurred while deleting your account. '
            'Please try again or contact support.',
        errorCode: 'unknown_error',
      );
    }
  }

  static Map<String, List<String>> getDeletionInfo() {
    return {
      'deleted': [
        'Personal information (name, phone number, profile picture)',
        'Shipping addresses',
        'Payment methods',
        'Wishlist items',
        'Shopping cart',
        'Chat messages and conversations',
        'Search history',
        'Loyalty points and rewards',
        'Currency preferences',
        'Account credentials',
      ],
      'anonymized': [
        'Order history (anonymized for legal and tax compliance)',
        'Order details will show "Deleted User" instead of your information',
      ],
    };
  }
}
