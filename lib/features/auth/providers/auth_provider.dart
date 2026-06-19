import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/models/user_model.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/security_utils.dart';

/// Identifiants OAuth Google (projet Google Cloud "DiakMoney").
class GoogleAuthConfig {
  static const webClientId =
      '258866377549-2bio70v18hfh374ru41kj1hjallfhbu3.apps.googleusercontent.com';
  static const iosClientId =
      '258866377549-kp9o95asiedd2lsm27e2b2c94aqie3kr.apps.googleusercontent.com';
}

enum AuthStatus { initial, loading, authenticated, unauthenticated, error }

class AuthState {
  static const _unset = Object();

  final AuthStatus status;
  final UserModel? user;
  final String? error;
  final String? pendingEmail;
  final String? pendingPhone;
  final String? pendingFirstName;
  final String? pendingLastName;
  final String? pendingRole;
  final String? pendingShopName;
  final String? pendingDistrict;
  final String? pendingAddress;
  final String? kycSubmissionStatus;
  final bool otpSent;
  final bool isRegistration;
  final bool requiresKycSubmission;
  final bool hasPinConfigured;

  const AuthState({
    this.status = AuthStatus.initial,
    this.user,
    this.error,
    this.pendingEmail,
    this.pendingPhone,
    this.pendingFirstName,
    this.pendingLastName,
    this.pendingRole,
    this.pendingShopName,
    this.pendingDistrict,
    this.pendingAddress,
    this.kycSubmissionStatus,
    this.otpSent = false,
    this.isRegistration = false,
    this.requiresKycSubmission = false,
    this.hasPinConfigured = false,
  });

  AuthState copyWith({
    AuthStatus? status,
    Object? user = _unset,
    Object? error = _unset,
    Object? pendingEmail = _unset,
    Object? pendingPhone = _unset,
    Object? pendingFirstName = _unset,
    Object? pendingLastName = _unset,
    Object? pendingRole = _unset,
    Object? pendingShopName = _unset,
    Object? pendingDistrict = _unset,
    Object? pendingAddress = _unset,
    Object? kycSubmissionStatus = _unset,
    bool? otpSent,
    bool? isRegistration,
    bool? requiresKycSubmission,
    bool? hasPinConfigured,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: identical(user, _unset) ? this.user : user as UserModel?,
      error: identical(error, _unset) ? this.error : error as String?,
      pendingEmail: identical(pendingEmail, _unset)
          ? this.pendingEmail
          : pendingEmail as String?,
      pendingPhone: identical(pendingPhone, _unset)
          ? this.pendingPhone
          : pendingPhone as String?,
      pendingFirstName: identical(pendingFirstName, _unset)
          ? this.pendingFirstName
          : pendingFirstName as String?,
      pendingLastName: identical(pendingLastName, _unset)
          ? this.pendingLastName
          : pendingLastName as String?,
      pendingRole: identical(pendingRole, _unset)
          ? this.pendingRole
          : pendingRole as String?,
      pendingShopName: identical(pendingShopName, _unset)
          ? this.pendingShopName
          : pendingShopName as String?,
      pendingDistrict: identical(pendingDistrict, _unset)
          ? this.pendingDistrict
          : pendingDistrict as String?,
      pendingAddress: identical(pendingAddress, _unset)
          ? this.pendingAddress
          : pendingAddress as String?,
      kycSubmissionStatus: identical(kycSubmissionStatus, _unset)
          ? this.kycSubmissionStatus
          : kycSubmissionStatus as String?,
      otpSent: otpSent ?? this.otpSent,
      isRegistration: isRegistration ?? this.isRegistration,
      requiresKycSubmission:
          requiresKycSubmission ?? this.requiresKycSubmission,
      hasPinConfigured: hasPinConfigured ?? this.hasPinConfigured,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier() : super(const AuthState());

  /// Restore la session Supabase au démarrage de l'app
  Future<bool> restoreSession() async {
    var session = SupabaseService.client.auth.currentSession;

    // supabase_flutter restaure la session de façon ASYNCHRONE après init et
    // émet AuthChangeEvent.initialSession quand c'est prêt. Si currentSession
    // est encore null, on attend cet événement (avec timeout de sécurité).
    if (session == null) {
      try {
        final initial = await SupabaseService.client.auth.onAuthStateChange
            .firstWhere((s) =>
                s.event == AuthChangeEvent.initialSession ||
                s.event == AuthChangeEvent.signedIn)
            .timeout(const Duration(seconds: 3));
        session = initial.session;
      } catch (_) {
        session = SupabaseService.client.auth.currentSession;
      }
    }
    if (session == null) return false;

    // Session expirée : tenter un rafraîchissement avant d'abandonner.
    // (Le refresh token reste valide bien plus longtemps que l'access token.)
    if (session.isExpired) {
      try {
        final res = await SupabaseService.client.auth.refreshSession();
        session = res.session;
      } catch (_) {
        await logout();
        return false;
      }
      if (session == null) {
        await logout();
        return false;
      }
    }

    try {
      await _hydrateAuthenticatedState(session.user.id);
      return true;
    } catch (_) {
      // Erreur réseau lors de l'hydratation : on garde la session (ne pas
      // forcer le re-login) et on laisse l'app continuer.
      return true;
    }
  }

  /// Connexion avec email + mot de passe
  Future<bool> login(String email, String password) async {
    state = state.copyWith(status: AuthStatus.loading, error: null);
    try {
      final response = await SupabaseService.client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      if (response.user == null) {
        state = state.copyWith(
          status: AuthStatus.error,
          error: 'Identifiants incorrects',
        );
        return false;
      }
      await _hydrateAuthenticatedState(response.user!.id);
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(
        status: AuthStatus.error,
        error: _mapError(e.message),
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        status: AuthStatus.error,
        error: 'Erreur de connexion',
      );
      return false;
    }
  }

  /// Connexion / inscription via Google (google_sign_in v7 + signInWithIdToken).
  /// Retourne true en cas de succès, false si annulé ou erreur (état mis à jour).
  Future<bool> signInWithGoogle() async {
    state = state.copyWith(status: AuthStatus.loading, error: null);
    try {
      final signIn = GoogleSignIn.instance;
      await signIn.initialize(
        serverClientId: GoogleAuthConfig.webClientId,
        clientId: GoogleAuthConfig.iosClientId,
      );

      // Tente une session légère, sinon déclenche le flux interactif.
      GoogleSignInAccount? account =
          await signIn.attemptLightweightAuthentication();
      account ??= await signIn.authenticate(scopeHint: ['email', 'profile']);

      final idToken = account.authentication.idToken;
      if (idToken == null) {
        state = state.copyWith(
          status: AuthStatus.error,
          error: 'Connexion Google : jeton manquant',
        );
        return false;
      }

      // L'access token n'est pas requis pour signInWithIdToken côté Supabase,
      // mais on le récupère s'il est disponible.
      final authz = await account.authorizationClient
          .authorizationForScopes(['email', 'profile']);

      final response = await SupabaseService.client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: authz?.accessToken,
      );

      if (response.user == null) {
        state = state.copyWith(
          status: AuthStatus.error,
          error: 'Connexion Google échouée',
        );
        return false;
      }

      // Crée le profil s'il n'existe pas encore (1ère connexion Google).
      // Le téléphone reste vide : il sera demandé ensuite (requis remittance).
      await _ensureProfileExists(
        userId: response.user!.id,
        fullName: account.displayName ?? response.user!.email ?? 'Utilisateur',
      );

      await _hydrateAuthenticatedState(response.user!.id);
      return true;
    } on GoogleSignInException catch (e) {
      // Annulation utilisateur = pas une erreur à afficher.
      if (e.code == GoogleSignInExceptionCode.canceled) {
        state = state.copyWith(status: AuthStatus.unauthenticated, error: null);
        return false;
      }
      state = state.copyWith(
        status: AuthStatus.error,
        error: 'Connexion Google indisponible',
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        status: AuthStatus.error,
        error: 'Erreur lors de la connexion Google',
      );
      return false;
    }
  }

  /// Connexion / inscription via Sign in with Apple (iOS natif).
  /// Apple ne fournit le nom qu'à la 1ère connexion -> on le capture ici.
  Future<bool> signInWithApple() async {
    state = state.copyWith(status: AuthStatus.loading, error: null);
    try {
      final rawNonce = SupabaseService.client.auth.generateRawNonce();
      final hashedNonce =
          sha256.convert(utf8.encode(rawNonce)).toString();

      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: hashedNonce,
      );

      final idToken = credential.identityToken;
      if (idToken == null) {
        state = state.copyWith(
          status: AuthStatus.error,
          error: 'Connexion Apple : jeton manquant',
        );
        return false;
      }

      final response = await SupabaseService.client.auth.signInWithIdToken(
        provider: OAuthProvider.apple,
        idToken: idToken,
        nonce: rawNonce,
      );

      if (response.user == null) {
        state = state.copyWith(
          status: AuthStatus.error,
          error: 'Connexion Apple échouée',
        );
        return false;
      }

      // Nom fourni uniquement à la 1ère connexion (sinon null).
      final fullName = [credential.givenName, credential.familyName]
          .where((e) => e != null && e.trim().isNotEmpty)
          .join(' ')
          .trim();
      await _ensureProfileExists(
        userId: response.user!.id,
        fullName: fullName.isNotEmpty
            ? fullName
            : (response.user!.email ?? 'Utilisateur'),
      );

      await _hydrateAuthenticatedState(response.user!.id);
      return true;
    } on SignInWithAppleAuthorizationException catch (e) {
      // Annulation utilisateur = pas une erreur à afficher.
      if (e.code == AuthorizationErrorCode.canceled) {
        state = state.copyWith(status: AuthStatus.unauthenticated, error: null);
        return false;
      }
      state = state.copyWith(
        status: AuthStatus.error,
        error: 'Connexion Apple indisponible',
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        status: AuthStatus.error,
        error: 'Erreur lors de la connexion Apple',
      );
      return false;
    }
  }

  /// Inscription avec email + mot de passe → envoie OTP par email
  Future<bool> register({
    required String firstName,
    required String lastName,
    required String phone,
    required String email,
    required String password,
    String role = 'user',
    String? shopName,
    String? district,
    String? address,
  }) async {
    state = state.copyWith(status: AuthStatus.loading, error: null);
    try {
      await SupabaseService.client.auth.signUp(
        email: email.trim(),
        password: password,
      );
      state = state.copyWith(
        status: AuthStatus.initial,
        pendingEmail: email.trim(),
        pendingPhone: phone.trim(),
        pendingFirstName: firstName.trim(),
        pendingLastName: lastName.trim(),
        pendingRole: role,
        pendingShopName: shopName?.trim(),
        pendingDistrict: district?.trim(),
        pendingAddress: address?.trim(),
        otpSent: true,
        isRegistration: true,
      );
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(
        status: AuthStatus.error,
        error: _mapError(e.message),
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        status: AuthStatus.error,
        error: "Erreur lors de l'inscription",
      );
      return false;
    }
  }

  /// Renvoyer l'OTP par email
  Future<bool> sendOtp(String email) async {
    state = state.copyWith(status: AuthStatus.loading, error: null);
    try {
      await SupabaseService.client.auth.resend(
        email: email.trim(),
        type: OtpType.signup,
      );
      state = state.copyWith(
        status: AuthStatus.initial,
        pendingEmail: email.trim(),
        otpSent: true,
      );
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(
        status: AuthStatus.error,
        error: _mapError(e.message),
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        status: AuthStatus.error,
        error: "Erreur d'envoi du code",
      );
      return false;
    }
  }

  /// Vérifier l'OTP reçu par email
  Future<bool> verifyOtp(String otp) async {
    state = state.copyWith(status: AuthStatus.loading, error: null);
    try {
      final response = await SupabaseService.client.auth.verifyOTP(
        email: state.pendingEmail!,
        token: otp,
        type: OtpType.signup,
      );
      if (response.user == null) {
        state = state.copyWith(
          status: AuthStatus.error,
          error: 'Code OTP invalide',
        );
        return false;
      }
      // Créer le profil après confirmation email
      if (state.isRegistration) {
        final userId = response.user!.id;
        final role = state.pendingRole ?? 'user';
        await SupabaseService.client.from('profiles').insert({
          'id': userId,
          'phone': state.pendingPhone,
          'full_name': '${state.pendingFirstName} ${state.pendingLastName}',
          'role': role,
          'kyc_tier': 'tier1',
          'status': 'active',
        });
        if (role == 'agent') {
          await SupabaseService.client.from('agents').insert({
            'user_id': userId,
            'shop_name': state.pendingShopName ?? '',
            'phone': state.pendingPhone,
            'district': state.pendingDistrict,
            'address': state.pendingAddress,
            'status': 'pending',
            'is_active': false,
          });
        }
      }
      state = state.copyWith(
        status: AuthStatus.initial,
        error: null,
        user: null,
        otpSent: false,
        pendingEmail: null,
        pendingPhone: null,
        pendingFirstName: null,
        pendingLastName: null,
        pendingRole: null,
        pendingShopName: null,
        pendingDistrict: null,
        pendingAddress: null,
        kycSubmissionStatus: null,
        isRegistration: false,
        requiresKycSubmission: false,
        hasPinConfigured: false,
      );
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(
        status: AuthStatus.error,
        error: _mapError(e.message),
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        status: AuthStatus.error,
        error: 'Erreur de vérification OTP',
      );
      return false;
    }
  }

  /// Sauvegarder le PIN (hashé SHA-256)
  Future<bool> savePin(String pin) async {
    final userId = SupabaseService.client.auth.currentUser?.id;
    if (userId == null) {
      state = state.copyWith(
        status: AuthStatus.error,
        error: 'Session expirée, reconnectez-vous',
      );
      return false;
    }

    final hashed = SecurityUtils.hashPin(pin);
    try {
      await SupabaseService.client
          .from('profiles')
          .update({'pin_hash': hashed})
          .eq('id', userId);
      await StorageService.saveTrustedDeviceLock(userId: userId, pin: pin);
      await _hydrateAuthenticatedState(userId);
      return true;
    } catch (_) {
      state = state.copyWith(
        status: AuthStatus.error,
        error: 'Impossible de configurer le PIN',
      );
      return false;
    }
  }

  Future<void> logout() async {
    try {
      await SupabaseService.client.auth.signOut();
    } catch (_) {
      // Ignore server error, force local sign-out regardless
    }
    await StorageService.clearAll();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  Future<bool> trustCurrentDeviceWithPin(String pin) async {
    final userId = SupabaseService.client.auth.currentUser?.id;
    if (userId == null) {
      state = state.copyWith(
        status: AuthStatus.error,
        error: 'Session expirée, reconnectez-vous',
      );
      return false;
    }

    try {
      final row = await SupabaseService.client
          .from('profiles')
          .select('pin_hash')
          .eq('id', userId)
          .single();

      final storedPinHash = (row['pin_hash'] as String?)?.trim() ?? '';
      if (storedPinHash.isEmpty) {
        state = state.copyWith(
          status: AuthStatus.error,
          error: 'Aucun PIN configure pour ce compte',
          hasPinConfigured: false,
        );
        return false;
      }

      if (storedPinHash != SecurityUtils.hashPin(pin)) {
        state = state.copyWith(
          status: AuthStatus.error,
          error: 'PIN incorrect',
        );
        return false;
      }

      await StorageService.saveTrustedDeviceLock(userId: userId, pin: pin);
      state = state.copyWith(error: null, hasPinConfigured: true);
      return true;
    } catch (_) {
      state = state.copyWith(
        status: AuthStatus.error,
        error: 'Impossible d’activer le déverrouillage rapide',
      );
      return false;
    }
  }

  Future<void> refreshAuthenticatedProfile() async {
    final userId = SupabaseService.client.auth.currentUser?.id;
    if (userId == null) return;
    await _hydrateAuthenticatedState(userId);
  }

  /// Mettre à jour le nom complet du profil
  Future<String?> updateProfile({
    required String firstName,
    required String lastName,
  }) async {
    final fullName = '${firstName.trim()} ${lastName.trim()}'.trim();
    try {
      await SupabaseService.client.rpc(
        'update_own_profile',
        params: {'p_full_name': fullName},
      );
      await refreshAuthenticatedProfile();
      return null; // succès
    } catch (e) {
      final msg = e.toString();
      final idx = msg.indexOf(': ');
      return idx >= 0 ? msg.substring(idx + 2) : msg;
    }
  }

  /// Envoyer un email de réinitialisation du mot de passe
  Future<String?> sendPasswordReset(String email) async {
    try {
      await SupabaseService.client.auth.resetPasswordForEmail(email.trim());
      return null; // succès
    } on AuthException catch (e) {
      return _mapError(e.message);
    } catch (_) {
      return 'Erreur lors de l\'envoi de l\'email';
    }
  }

  /// Demander la suppression du compte
  Future<String?> requestAccountDeletion(String? reason) async {
    try {
      await SupabaseService.client.rpc(
        'request_account_deletion',
        params: (reason != null && reason.isNotEmpty)
            ? {'p_reason': reason}
            : {},
      );
      await logout();
      return null;
    } catch (e) {
      final msg = e.toString();
      final idx = msg.indexOf(': ');
      return idx >= 0 ? msg.substring(idx + 2) : msg;
    }
  }

  /// Crée une ligne profile si elle n'existe pas (cas connexion Google initiale).
  Future<void> _ensureProfileExists({
    required String userId,
    required String fullName,
  }) async {
    final existing = await SupabaseService.client
        .from('profiles')
        .select('id')
        .eq('id', userId)
        .maybeSingle();
    if (existing != null) return;

    await SupabaseService.client.from('profiles').insert({
      'id': userId,
      'phone': '', // À compléter par l'utilisateur (requis pour les transferts)
      'full_name': fullName,
      'role': 'user',
      'kyc_tier': 'tier1',
      'status': 'active',
    });
  }

  Future<void> _hydrateAuthenticatedState(String userId) async {
    final profileData = await SupabaseService.client
        .from('profiles')
        .select()
        .eq('id', userId)
        .single();
    final user = UserModel.fromJson(profileData);
    final kycState = await _loadKycSubmissionState(userId, user.role);
    state = state.copyWith(
      status: AuthStatus.authenticated,
      user: user,
      error: null,
      requiresKycSubmission: kycState.requiresSubmission,
      kycSubmissionStatus: kycState.latestStatus,
      hasPinConfigured:
          (profileData['pin_hash'] as String?)?.trim().isNotEmpty == true,
    );
  }

  Future<({bool requiresSubmission, String? latestStatus})>
  _loadKycSubmissionState(String userId, UserRole role) async {
    if (role != UserRole.client &&
        role != UserRole.agent &&
        role != UserRole.merchant) {
      return (requiresSubmission: false, latestStatus: null);
    }

    try {
      final rows = await SupabaseService.client
          .from('kyc_documents')
          .select('status')
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(1);

      if (rows.isNotEmpty) {
        final latest = rows.first;
        final status = latest['status'] as String? ?? 'pending';
        return (
          requiresSubmission: status != 'pending' && status != 'approved',
          latestStatus: status,
        );
      }
    } catch (_) {
      return (requiresSubmission: false, latestStatus: null);
    }

    return (requiresSubmission: true, latestStatus: null);
  }

  String _mapError(String message) {
    if (message.contains('Invalid login credentials')) {
      return 'Identifiants incorrects';
    }
    if (message.contains('User already registered')) {
      return 'Cet email est déjà enregistré';
    }
    if (message.contains('Email not confirmed')) {
      return 'Email non confirmé, vérifiez votre boite mail';
    }
    if (message.contains('Token has expired') ||
        message.contains('Otp has expired')) {
      return 'Code OTP expiré';
    }
    if (message.contains('Invalid Otp') || message.contains('invalid')) {
      return 'Code OTP invalide';
    }
    if (message.contains('rate limit')) {
      return 'Trop de tentatives, réessayez plus tard';
    }
    return message;
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>(
  (ref) => AuthNotifier(),
);
