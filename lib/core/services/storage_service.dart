import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../constants/app_constants.dart';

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

  static Future<void> savePin(String pin) async {
    await _storage.write(key: AppConstants.keyUserPin, value: pin);
  }

  static Future<String?> getPin() async {
    return _storage.read(key: AppConstants.keyUserPin);
  }

  static Future<bool> verifyPin(String pin) async {
    final stored = await getPin();
    return stored == pin;
  }

  static Future<void> saveUserId(String id) async {
    await _storage.write(key: AppConstants.keyUserId, value: id);
  }

  static Future<String?> getUserId() async {
    return _storage.read(key: AppConstants.keyUserId);
  }

  static Future<void> clearAll() async {
    await _storage.deleteAll();
  }
}
