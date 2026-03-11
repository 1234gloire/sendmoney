import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'routes.dart';
import '../features/splash/splash_screen.dart';
import '../features/auth/screens/login_screen.dart';
import '../features/auth/screens/register_screen.dart';
import '../features/auth/screens/otp_screen.dart';
import '../features/auth/screens/create_pin_screen.dart';
import '../features/wallet/screens/home_screen.dart';
import '../features/transfer/screens/transfer_screen.dart';
import '../features/transfer/screens/transfer_confirm_screen.dart';
import '../features/agent/screens/cash_in_screen.dart';
import '../features/agent/screens/cash_out_screen.dart';
import '../features/merchant/screens/scan_qr_screen.dart';
import '../features/merchant/screens/merchant_pay_screen.dart';
import '../features/history/screens/history_screen.dart';
import '../features/profile/screens/profile_screen.dart';
import 'app_shell.dart';

final appRouter = GoRouter(
  initialLocation: AppRoutes.splash,
  routes: [
    GoRoute(
      path: AppRoutes.splash,
      builder: (_, __) => const SplashScreen(),
    ),
    GoRoute(
      path: AppRoutes.login,
      builder: (_, __) => const LoginScreen(),
    ),
    GoRoute(
      path: AppRoutes.register,
      builder: (_, __) => const RegisterScreen(),
    ),
    GoRoute(
      path: AppRoutes.otp,
      builder: (_, state) {
        final extra = state.extra as Map<String, dynamic>? ?? {};
        return OtpScreen(
          phone: extra['phone'] as String? ?? '',
          isRegister: extra['isRegister'] as bool? ?? false,
        );
      },
    ),
    GoRoute(
      path: AppRoutes.createPin,
      builder: (_, __) => const CreatePinScreen(),
    ),
    ShellRoute(
      builder: (_, state, child) => AppShell(location: state.uri.toString(), child: child),
      routes: [
        GoRoute(
          path: AppRoutes.home,
          builder: (_, __) => const HomeScreen(),
        ),
        GoRoute(
          path: AppRoutes.history,
          builder: (_, __) => const HistoryScreen(),
        ),
        GoRoute(
          path: AppRoutes.profile,
          builder: (_, __) => const ProfileScreen(),
        ),
      ],
    ),
    GoRoute(
      path: AppRoutes.transfer,
      builder: (_, __) => const TransferScreen(),
    ),
    GoRoute(
      path: AppRoutes.transferConfirm,
      builder: (_, state) {
        final extra = state.extra as Map<String, dynamic>? ?? {};
        return TransferConfirmScreen(
          phone: extra['phone'] as String? ?? '',
          amount: (extra['amount'] as num?)?.toDouble() ?? 0,
          fee: (extra['fee'] as num?)?.toDouble() ?? 0,
          description: extra['description'] as String?,
        );
      },
    ),
    GoRoute(
      path: AppRoutes.cashIn,
      builder: (_, __) => const CashInScreen(),
    ),
    GoRoute(
      path: AppRoutes.cashOut,
      builder: (_, __) => const CashOutScreen(),
    ),
    GoRoute(
      path: AppRoutes.scanQr,
      builder: (_, __) => const ScanQrScreen(),
    ),
    GoRoute(
      path: AppRoutes.merchantPay,
      builder: (_, state) {
        final extra = state.extra as Map<String, dynamic>? ?? {};
        return MerchantPayScreen(qrData: extra['qrData'] as String? ?? '');
      },
    ),
    GoRoute(
      path: AppRoutes.notifications,
      builder: (_, __) => const _NotificationsScreen(),
    ),
  ],
);

class _NotificationsScreen extends StatelessWidget {
  const _NotificationsScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _notifTile(Icons.swap_horiz_rounded, 'Transfert envoyé', 'Vous avez envoyé 15 000 FCFA à Marie Nguesso', '14:32'),
          _notifTile(Icons.add_circle_outline_rounded, 'Dépôt reçu', 'Votre compte a été crédité de 50 000 FCFA', 'Hier'),
          _notifTile(Icons.store_outlined, 'Paiement QR', 'Paiement de 8 500 FCFA à Casino Supermarché', 'Il y a 2 jours'),
        ],
      ),
    );
  }

  Widget _notifTile(IconData icon, String title, String body, String time) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE9ECEF)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(color: const Color(0xFF00C853).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: const Color(0xFF00C853), size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(body, style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(time, style: const TextStyle(fontSize: 11, color: Color(0xFFADB5BD))),
        ],
      ),
    );
  }
}
