import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Stockage sécurisé du PIN de transfert, déverrouillable par biométrie.
///
/// Le serveur exige le PIN (hashé) pour valider un envoi. Pour permettre la
/// confirmation par Face ID/empreinte, on conserve le PIN dans le Keychain
/// (iOS) / Keystore (Android) chiffré par l'OS. Après une authentification
/// biométrique réussie, on récupère ce PIN et on l'envoie au serveur.
///
/// ⚠️ Sécurité : le secret reste dans le stockage chiffré de l'OS. La biométrie
/// sert de "porte" applicative. Pour un durcissement maximal en prod, on pourra
/// lier l'entrée Keychain à `BiometricAccessControl` (accès conditionné par
/// l'OS lui-même) — amélioration future.
class RemittanceAuthStore {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static String _pinKey(String userId) => 'remit_pin_$userId';
  static String _bioKey(String userId) => 'remit_bio_$userId';

  /// Mémorise le PIN (en clair, dans le stockage chiffré OS) pour cet utilisateur.
  static Future<void> savePin({
    required String userId,
    required String pin,
  }) async {
    await _storage.write(key: _pinKey(userId), value: pin);
  }

  /// Récupère le PIN mémorisé, ou null s'il n'y en a pas.
  static Future<String?> getPin(String userId) {
    return _storage.read(key: _pinKey(userId));
  }

  static Future<bool> hasPin(String userId) async {
    final v = await _storage.read(key: _pinKey(userId));
    return v != null && v.isNotEmpty;
  }

  static Future<void> clear(String userId) async {
    await _storage.delete(key: _pinKey(userId));
    await _storage.delete(key: _bioKey(userId));
  }

  /// Préférence : l'utilisateur veut-il confirmer par biométrie ?
  static Future<void> setBiometricEnabled({
    required String userId,
    required bool enabled,
  }) async {
    await _storage.write(key: _bioKey(userId), value: enabled ? '1' : '0');
  }

  static Future<bool> isBiometricEnabled(String userId) async {
    final v = await _storage.read(key: _bioKey(userId));
    return v == '1';
  }
}
