import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models/user_model.dart';
import '../features/agent/screens/agent_commission_screen.dart';
import '../features/agent/screens/cash_in_screen.dart';
import '../features/agent/screens/agent_cashin_scan_screen.dart';
import '../features/agent/screens/agent_cashout_scan_screen.dart';
import '../features/agent/screens/cash_out_screen.dart';
import '../features/auth/providers/auth_provider.dart';
import '../features/auth/screens/create_pin_screen.dart';
import '../features/auth/screens/login_screen.dart';
import '../features/auth/screens/otp_screen.dart';
import '../features/auth/screens/unlock_screen.dart';
import '../features/auth/screens/unlock_setup_screen.dart';
import '../features/auth/screens/register_agent_screen.dart';
import '../features/auth/screens/register_screen.dart';
import '../features/backoffice/screens/backoffice_web_access_screen.dart';
import '../core/models/transaction_model.dart';
import '../features/history/screens/report_dispute_screen.dart';
import '../features/notifications/screens/notifications_screen.dart';
import '../features/kyc/screens/kyc_submission_screen.dart';
import '../features/merchant/screens/merchant_pay_screen.dart';
import '../features/merchant/screens/merchant_sales_screen.dart';
import '../features/merchant/screens/scan_qr_screen.dart';
import '../features/remittance/screens/remittance_flow_screen.dart';
import '../features/remittance/screens/remittance_home_screen.dart';
import '../features/remittance/screens/remittance_profile_screen.dart';
import '../features/remittance/screens/remittance_security_screen.dart';
import '../features/remittance/screens/remittance_unlock_screen.dart';
import '../features/remittance/screens/remittance_edit_profile_screen.dart';
import '../features/remittance/screens/remittance_help_screen.dart';
import '../features/remittance/screens/remittance_legal_screen.dart';
import '../features/splash/splash_screen.dart';
import '../features/transfer/screens/transfer_confirm_screen.dart';
import '../features/transfer/screens/transfer_screen.dart';
import 'routes.dart';

const List<UserRole> _walletRoles = <UserRole>[
  UserRole.client,
  UserRole.agent,
  UserRole.merchant,
];

final appRouter = GoRouter(
  initialLocation: AppRoutes.splash,
  routes: [
    GoRoute(path: AppRoutes.splash, builder: (_, __) => const SplashScreen()),
    GoRoute(path: AppRoutes.login, builder: (_, __) => const LoginScreen()),
    GoRoute(path: AppRoutes.unlock, builder: (_, __) => const UnlockScreen()),
    GoRoute(
      path: AppRoutes.backofficeAccess,
      builder: (_, __) => const BackofficeWebAccessScreen(),
    ),
    GoRoute(
      path: AppRoutes.unlockSetup,
      builder: (_, __) => const UnlockSetupScreen(),
    ),
    GoRoute(
      path: AppRoutes.register,
      builder: (_, __) => const RegisterScreen(),
    ),
    GoRoute(
      path: AppRoutes.registerAgent,
      builder: (_, __) => const RegisterAgentScreen(),
    ),
    GoRoute(
      path: AppRoutes.otp,
      builder: (_, state) {
        final extra = state.extra as Map<String, dynamic>? ?? {};
        return OtpScreen(
          email: extra['email'] as String? ?? '',
          isRegister: extra['isRegister'] as bool? ?? false,
        );
      },
    ),
    GoRoute(
      path: AppRoutes.createPin,
      builder: (_, state) {
        final extra = state.extra as Map<String, dynamic>? ?? {};
        return CreatePinScreen(
          showKycOnboarding: extra['showKycOnboarding'] as bool? ?? false,
        );
      },
    ),
    // KYC en route autonome (plus de ShellRoute/AppShell domestique).
    GoRoute(
      path: AppRoutes.kyc,
      builder: (_, state) => _RoleGate(
        allowedRoles: _walletRoles,
        message: 'La verification KYC est reservee aux comptes operationnels.',
        child: KycSubmissionScreen(
          fromOnboarding: state.uri.queryParameters['source'] == 'onboarding',
        ),
      ),
    ),
    GoRoute(
      path: AppRoutes.transfer,
      builder: (_, state) {
        final extra = state.extra as Map<String, dynamic>? ?? {};
        return _RoleGate(
          allowedRoles: _walletRoles,
          message:
              'Cette operation est reservee aux comptes client, agent ou marchand.',
          child: TransferScreen(prefillPhone: extra['prefillPhone'] as String?),
        );
      },
    ),
    GoRoute(
      path: AppRoutes.transferConfirm,
      builder: (_, state) {
        final extra = state.extra as Map<String, dynamic>? ?? {};
        return _RoleGate(
          allowedRoles: _walletRoles,
          message:
              'La confirmation de transfert est reservee aux comptes operationnels.',
          child: TransferConfirmScreen(
            phone: extra['phone'] as String? ?? '',
            recipientName: extra['recipientName'] as String?,
            amount: (extra['amount'] as num?)?.toDouble() ?? 0,
            fee: (extra['fee'] as num?)?.toDouble() ?? 0,
            description: extra['description'] as String?,
          ),
        );
      },
    ),
    GoRoute(
      path: AppRoutes.remittanceHome,
      builder: (_, __) => const _RoleGate(
        allowedRoles: _walletRoles,
        message: 'Accès réservé aux comptes opérationnels.',
        child: RemittanceHomeScreen(),
      ),
    ),
    GoRoute(
      path: AppRoutes.remittance,
      builder: (_, __) => const _RoleGate(
        allowedRoles: _walletRoles,
        message:
            'Le transfert international est reserve aux comptes operationnels.',
        child: RemittanceFlowScreen(),
      ),
    ),
    GoRoute(
      path: AppRoutes.remittanceProfile,
      builder: (_, __) => const _RoleGate(
        allowedRoles: _walletRoles,
        message: 'Accès réservé aux comptes opérationnels.',
        child: RemittanceProfileScreen(),
      ),
    ),
    GoRoute(
      path: AppRoutes.remittanceSecurity,
      builder: (_, __) => const _RoleGate(
        allowedRoles: _walletRoles,
        message: 'Accès réservé aux comptes opérationnels.',
        child: RemittanceSecurityScreen(),
      ),
    ),
    GoRoute(
      path: AppRoutes.remittanceUnlock,
      builder: (_, __) => const RemittanceUnlockScreen(),
    ),
    GoRoute(
      path: AppRoutes.remittanceEditProfile,
      builder: (_, __) => const _RoleGate(
        allowedRoles: _walletRoles,
        message: 'Accès réservé aux comptes opérationnels.',
        child: RemittanceEditProfileScreen(),
      ),
    ),
    GoRoute(
      path: AppRoutes.remittanceHelp,
      builder: (_, __) => const RemittanceHelpScreen(),
    ),
    GoRoute(
      path: AppRoutes.legalTerms,
      builder: (_, __) => const RemittanceLegalScreen(doc: LegalDoc.terms),
    ),
    GoRoute(
      path: AppRoutes.legalPrivacy,
      builder: (_, __) => const RemittanceLegalScreen(doc: LegalDoc.privacy),
    ),
    GoRoute(
      path: AppRoutes.legalMentions,
      builder: (_, __) => const RemittanceLegalScreen(doc: LegalDoc.legal),
    ),
    GoRoute(
      path: AppRoutes.cashIn,
      builder: (_, __) => const _RoleGate(
        allowedRoles: <UserRole>[UserRole.agent],
        message: 'Le depot client est reserve aux agents.',
        child: CashInScreen(),
      ),
    ),
    GoRoute(
      path: AppRoutes.agentCashInScan,
      builder: (_, __) => const _RoleGate(
        allowedRoles: <UserRole>[UserRole.agent],
        message: 'Le scan QR client pour depot est reserve aux agents.',
        child: AgentCashInScanScreen(),
      ),
    ),
    GoRoute(
      path: AppRoutes.cashOut,
      builder: (_, __) => const _RoleGate(
        allowedRoles: <UserRole>[UserRole.client],
        message: 'Le retrait QR est reserve aux clients.',
        child: CashOutScreen(),
      ),
    ),
    GoRoute(
      path: AppRoutes.agentCashOutScan,
      builder: (_, __) => const _RoleGate(
        allowedRoles: <UserRole>[UserRole.agent],
        message: 'Le scan de retrait QR est reserve aux agents.',
        child: AgentCashOutScanScreen(),
      ),
    ),
    GoRoute(
      path: AppRoutes.scanQr,
      builder: (_, __) => const _RoleGate(
        allowedRoles: _walletRoles,
        message: 'Le scan QR est reserve aux comptes operationnels.',
        child: ScanQrScreen(),
      ),
    ),
    GoRoute(
      path: AppRoutes.merchantPay,
      builder: (_, state) {
        final extra = state.extra as Map<String, dynamic>? ?? {};
        return _RoleGate(
          allowedRoles: _walletRoles,
          message:
              'Le paiement marchand est reserve aux comptes operationnels.',
          child: MerchantPayScreen(qrData: extra['qrData'] as String? ?? ''),
        );
      },
    ),
    GoRoute(
      path: AppRoutes.notifications,
      builder: (_, __) => const NotificationsScreen(),
    ),
    GoRoute(
      path: AppRoutes.agentCommission,
      builder: (_, __) => const _RoleGate(
        allowedRoles: <UserRole>[UserRole.agent],
        message: 'L\'ecran de commissions est reserve aux agents.',
        child: AgentCommissionScreen(),
      ),
    ),
    GoRoute(
      path: AppRoutes.merchantSales,
      builder: (_, __) => const _RoleGate(
        allowedRoles: <UserRole>[UserRole.merchant],
        message: 'L\'espace ventes est reserve aux marchands.',
        child: MerchantSalesScreen(),
      ),
    ),
    GoRoute(
      path: AppRoutes.backofficeDashboard,
      builder: (_, __) => const BackofficeWebAccessScreen(webPath: '/dashboard'),
    ),
    GoRoute(
      path: AppRoutes.backofficeUsers,
      builder: (_, __) => const BackofficeWebAccessScreen(webPath: '/users'),
    ),
    GoRoute(
      path: AppRoutes.backofficeTransactions,
      builder: (_, __) =>
          const BackofficeWebAccessScreen(webPath: '/transactions'),
    ),
    GoRoute(
      path: AppRoutes.backofficeAgents,
      builder: (_, __) => const BackofficeWebAccessScreen(webPath: '/agents'),
    ),
    GoRoute(
      path: AppRoutes.backofficeMerchants,
      builder: (_, __) =>
          const BackofficeWebAccessScreen(webPath: '/merchants'),
    ),
    GoRoute(
      path: AppRoutes.backofficeAudit,
      builder: (_, __) => const BackofficeWebAccessScreen(webPath: '/audit'),
    ),
    GoRoute(
      path: AppRoutes.backofficeKyc,
      builder: (_, __) => const BackofficeWebAccessScreen(webPath: '/kyc'),
    ),
    GoRoute(
      path: AppRoutes.backofficeDisputes,
      builder: (_, __) => const BackofficeWebAccessScreen(webPath: '/disputes'),
    ),
    GoRoute(
      path: '/backoffice/users/:userId',
      builder: (_, state) => BackofficeWebAccessScreen(
        webPath: '/users/${state.pathParameters['userId']!}',
      ),
    ),
    // Report dispute (client)
    GoRoute(
      path: AppRoutes.reportDispute,
      builder: (_, state) {
        final extra = state.extra as Map<String, dynamic>? ?? {};
        return ReportDisputeScreen(
          transactionId:        extra['transactionId'] as String? ?? '',
          transactionType:      extra['transactionType'] as TransactionType? ??
              TransactionType.transfer,
          transactionAmount:    (extra['transactionAmount'] as num?)?.toDouble() ?? 0,
          transactionReference: extra['transactionReference'] as String?,
        );
      },
    ),
    // Dispute detail (hors shell pour pleine page)
    GoRoute(
      path: '/backoffice/disputes/:id',
      builder: (_, state) => BackofficeWebAccessScreen(
        webPath: '/disputes/${state.pathParameters['id']!}',
      ),
    ),
  ],
);

// ─── Role Gate ────────────────────────────────────────────────────────────────

class _RoleGate extends ConsumerWidget {
  final List<UserRole> allowedRoles;
  final Widget child;
  final String message;

  const _RoleGate({
    required this.allowedRoles,
    required this.child,
    required this.message,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final user = authState.user;

    if (authState.status == AuthStatus.loading ||
        authState.status == AuthStatus.initial) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (user == null) {
      return const _RoleBlockedScreen(
        title: 'Connexion requise',
        message: 'Connectez-vous pour acceder a cet ecran.',
        actionLabel: 'Se connecter',
        actionRoute: AppRoutes.login,
      );
    }

    if (!allowedRoles.contains(user.role)) {
      return _RoleBlockedScreen(
        title: 'Acces limite',
        message: message,
        actionLabel: 'Retour accueil',
        actionRoute: AppRoutes.remittanceHome,
      );
    }

    return child;
  }
}

class _RoleBlockedScreen extends StatelessWidget {
  final String title;
  final String message;
  final String actionLabel;
  final String actionRoute;

  const _RoleBlockedScreen({
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.actionRoute,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.lock_outline_rounded,
                size: 56,
                color: Color(0xFF6B7280),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: Color(0xFF6B7280)),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () => context.go(actionRoute),
                child: Text(actionLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
