import 'package:local_auth/local_auth.dart';

class BiometricAvailability {
  final bool isSupported;
  final List<BiometricType> availableTypes;

  const BiometricAvailability({
    required this.isSupported,
    required this.availableTypes,
  });

  bool get isAvailable => isSupported && availableTypes.isNotEmpty;

  String get displayLabel {
    if (availableTypes.contains(BiometricType.face)) {
      return 'Face ID';
    }
    if (availableTypes.contains(BiometricType.fingerprint)) {
      return 'Empreinte';
    }
    if (availableTypes.contains(BiometricType.strong) ||
        availableTypes.contains(BiometricType.weak)) {
      return 'Biométrie';
    }
    return 'Biométrie';
  }
}

class BiometricService {
  static final LocalAuthentication _localAuth = LocalAuthentication();

  static Future<BiometricAvailability> getAvailability() async {
    try {
      final isSupported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      final availableTypes = canCheck
          ? await _localAuth.getAvailableBiometrics()
          : const <BiometricType>[];

      return BiometricAvailability(
        isSupported: isSupported,
        availableTypes: availableTypes,
      );
    } catch (_) {
      return const BiometricAvailability(
        isSupported: false,
        availableTypes: <BiometricType>[],
      );
    }
  }

  static Future<bool> authenticate({required String reason}) async {
    try {
      return await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
          useErrorDialogs: true,
        ),
      );
    } catch (_) {
      return false;
    }
  }
}
