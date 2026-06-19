import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/services/storage_service.dart';
import '../../core/services/supabase_service.dart';
import '../../app/routes.dart';
import '../auth/providers/auth_provider.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    // Pulsation douce du logo (respiration) : part de 1.0 (taille du launch
    // natif) pour une transition fluide, puis oscille légèrement en boucle.
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _scale = Tween<double>(begin: 1.0, end: 1.06).animate(
      CurvedAnimation(parent: _pulse, curve: Curves.easeInOut),
    );
    // Navigue dès que la session est vérifiée (le launch natif a déjà montré
    // le logo, on enchaîne directement sans délai artificiel).
    _navigate();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _navigate() async {
    if (!mounted) return;
    final hasSession = await ref.read(authProvider.notifier).restoreSession();
    if (!mounted) return;
    if (!hasSession) {
      context.go(AppRoutes.login);
      return;
    }
    final authState = ref.read(authProvider);
    final user = authState.user;

    // Déverrouillage rapide : si un verrou PIN est configuré sur l'appareil,
    // on demande le PIN/biométrie au lieu de rouvrir directement l'app.
    // On se base sur l'ID de session Supabase (robuste même si le profil n'a
    // pas pu être hydraté à cause du réseau).
    final sessionUserId =
        SupabaseService.client.auth.currentSession?.user.id ?? user?.id;
    if (sessionUserId != null && user != null && isWalletRole(user.role)) {
      if (!authState.hasPinConfigured) {
        context.go(AppRoutes.createPin);
        return;
      }

      final hasLock = await StorageService.hasTrustedDeviceLock(sessionUserId);
      if (!mounted) return;
      if (hasLock) {
        context.go(AppRoutes.unlock);
        return;
      }

      context.go(AppRoutes.unlockSetup);
      return;
    }

    if (!mounted) return;
    context.go(
      defaultRouteForResolvedAuth(
        user,
        requiresKycSubmission: authState.requiresKycSubmission,
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    // Fond IDENTIQUE au launch screen natif (#F0F4FF) + logo centré à la même
    // taille (310) : la transition launch natif -> splash est invisible.
    return Scaffold(
      backgroundColor: const Color(0xFFF0F4FF),
      body: Stack(
        children: [
          // Logo centré (taille du launch natif) avec pulsation douce.
          Center(
            child: ScaleTransition(
              scale: _scale,
              child: Image.asset(
                'assets/images/diakmoney_logo.png',
                width: 310,
                fit: BoxFit.contain,
              ),
            ),
          ),
          // Sous-titre + loader ancrés en bas (n'affectent pas le centrage du logo).
          Positioned(
            left: 0,
            right: 0,
            bottom: 80,
            child: Column(
              children: [
                Text(
                  'Envoyez de l\'argent à vos proches',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    color: const Color(0xFF6E7191),
                  ),
                ),
                const SizedBox(height: 24),
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    color: Color(0xFF2A2F6B),
                    strokeWidth: 2.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
