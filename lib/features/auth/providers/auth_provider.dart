import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/models/user_model.dart';
import '../../../core/services/storage_service.dart';

enum AuthStatus { initial, loading, authenticated, unauthenticated, error }

class AuthState {
  final AuthStatus status;
  final UserModel? user;
  final String? error;
  final String? pendingPhone;
  final bool otpSent;

  const AuthState({
    this.status = AuthStatus.initial,
    this.user,
    this.error,
    this.pendingPhone,
    this.otpSent = false,
  });

  AuthState copyWith({
    AuthStatus? status,
    UserModel? user,
    String? error,
    String? pendingPhone,
    bool? otpSent,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      error: error ?? this.error,
      pendingPhone: pendingPhone ?? this.pendingPhone,
      otpSent: otpSent ?? this.otpSent,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier() : super(const AuthState());

  Future<bool> login(String phone, String password) async {
    state = state.copyWith(status: AuthStatus.loading, error: null);
    try {
      await Future.delayed(const Duration(seconds: 1));
      final user = UserModel(
        id: 'usr_001',
        firstName: 'Jean',
        lastName: 'Mbemba',
        phone: phone,
        role: UserRole.client,
        kycTier: KycTier.tier1,
        status: AccountStatus.active,
        createdAt: DateTime.now(),
      );
      await StorageService.saveToken('mock_token_$phone');
      await StorageService.saveUserId(user.id);
      state = state.copyWith(status: AuthStatus.authenticated, user: user);
      return true;
    } catch (e) {
      state = state.copyWith(status: AuthStatus.error, error: 'Identifiants incorrects');
      return false;
    }
  }

  Future<bool> sendOtp(String phone) async {
    state = state.copyWith(status: AuthStatus.loading, error: null);
    try {
      await Future.delayed(const Duration(seconds: 1));
      state = state.copyWith(status: AuthStatus.initial, pendingPhone: phone, otpSent: true);
      return true;
    } catch (e) {
      state = state.copyWith(status: AuthStatus.error, error: 'Erreur envoi OTP');
      return false;
    }
  }

  Future<bool> verifyOtp(String otp) async {
    state = state.copyWith(status: AuthStatus.loading, error: null);
    try {
      await Future.delayed(const Duration(milliseconds: 800));
      if (otp == '123456') {
        state = state.copyWith(status: AuthStatus.initial, otpSent: false);
        return true;
      }
      state = state.copyWith(status: AuthStatus.error, error: 'Code OTP invalide');
      return false;
    } catch (e) {
      state = state.copyWith(status: AuthStatus.error, error: 'Erreur vérification OTP');
      return false;
    }
  }

  Future<bool> register({
    required String firstName,
    required String lastName,
    required String phone,
    required String password,
  }) async {
    state = state.copyWith(status: AuthStatus.loading, error: null);
    try {
      await Future.delayed(const Duration(seconds: 1));
      state = state.copyWith(status: AuthStatus.initial, pendingPhone: phone, otpSent: true);
      return true;
    } catch (e) {
      state = state.copyWith(status: AuthStatus.error, error: 'Erreur inscription');
      return false;
    }
  }

  Future<bool> savePin(String pin) async {
    await StorageService.savePin(pin);
    return true;
  }

  Future<void> logout() async {
    await StorageService.clearAll();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) => AuthNotifier());
