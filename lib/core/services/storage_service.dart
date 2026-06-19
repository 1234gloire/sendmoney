import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../constants/app_constants.dart';
import '../utils/security_utils.dart';

class StorageService {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static Future<void> saveToken(String token) async {
    await _storage.write(key: AppConstants.keyAuthToken, value: token);
  }

  static Future<String?> getToken() async {
    return _storage.read(key: AppConstants.keyAuthToken);
  }

  static Future<void> saveRefreshToken(String token) async {
    await _storage.write(key: AppConstants.keyRefreshToken, value: token);
  }

  static Future<String?> getRefreshToken() async {
    return _storage.read(key: AppConstants.keyRefreshToken);
  }

  static Future<void> saveUserId(String id) async {
    await _storage.write(key: AppConstants.keyUserId, value: id);
  }

  static Future<String?> getUserId() async {
    return _storage.read(key: AppConstants.keyUserId);
  }

  static Future<void> saveTrustedDeviceLock({
    required String userId,
    required String pin,
  }) async {
    await _storage.write(key: AppConstants.keyTrustedUserId, value: userId);
    await _storage.write(
      key: AppConstants.keyUnlockPinHash,
      value: SecurityUtils.hashDevicePin(userId: userId, pin: pin),
    );
  }

  static Future<bool> hasTrustedDeviceLock(String userId) async {
    final trustedUserId = await _storage.read(
      key: AppConstants.keyTrustedUserId,
    );
    final unlockPinHash = await _storage.read(
      key: AppConstants.keyUnlockPinHash,
    );
    return trustedUserId == userId &&
        unlockPinHash != null &&
        unlockPinHash.isNotEmpty;
  }

  static Future<bool> verifyTrustedDevicePin({
    required String userId,
    required String pin,
  }) async {
    final trustedUserId = await _storage.read(
      key: AppConstants.keyTrustedUserId,
    );
    final storedHash = await _storage.read(key: AppConstants.keyUnlockPinHash);
    if (trustedUserId != userId || storedHash == null || storedHash.isEmpty) {
      return false;
    }

    return storedHash == SecurityUtils.hashDevicePin(userId: userId, pin: pin);
  }

  static Future<void> clearTrustedDeviceLock() async {
    final trustedUserId = await _storage.read(
      key: AppConstants.keyTrustedUserId,
    );
    await _storage.delete(key: AppConstants.keyTrustedUserId);
    await _storage.delete(key: AppConstants.keyUnlockPinHash);
    if (trustedUserId != null && trustedUserId.isNotEmpty) {
      await _storage.delete(key: _biometricKey(trustedUserId));
    }
  }

  static Future<void> saveBiometricUnlockPreference({
    required String userId,
    required bool enabled,
  }) async {
    await _storage.write(
      key: _biometricKey(userId),
      value: enabled ? 'true' : 'false',
    );
  }

  static Future<bool> isBiometricUnlockEnabled(String userId) async {
    final value = await _storage.read(key: _biometricKey(userId));
    return value == 'true';
  }

  static Future<void> saveHiddenRemittanceId({
    required String userId,
    required String remittanceId,
  }) async {
    final ids = await getHiddenRemittanceIds(userId);
    ids.add(remittanceId);
    await _storage.write(
      key: _hiddenRemittancesKey(userId),
      value: ids.join(','),
    );
  }

  static Future<Set<String>> getHiddenRemittanceIds(String userId) async {
    final value = await _storage.read(key: _hiddenRemittancesKey(userId));
    if (value == null || value.trim().isEmpty) return <String>{};

    return value
        .split(',')
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();
  }

  static String _biometricKey(String userId) {
    return '${AppConstants.keyBiometricUnlockEnabled}_$userId';
  }

  static String _hiddenRemittancesKey(String userId) {
    return 'hidden_remittances_$userId';
  }

  static Future<void> clearAll() async {
    await _storage.deleteAll();
  }
}
