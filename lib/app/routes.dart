import '../core/models/user_model.dart';

class AppRoutes {
  static const splash = '/';
  static const login = '/login';
  static const register = '/register';
  static const registerAgent = '/register-agent';
  static const otp = '/otp';
  static const createPin = '/create-pin';
  static const completeProfile = '/complete-profile';
  static const unlock = '/unlock';
  static const unlockSetup = '/unlock-setup';

  static const home = '/home';
  static const transfer = '/transfer';
  static const transferConfirm = '/transfer/confirm';
  static const remittance = '/remittance';
  static const remittanceHome = '/remittance-home';
  static const remittanceHistory = '/remittance-history';
  static const remittanceProfile = '/remittance-profile';
  static const remittanceSecurity = '/remittance-security';
  static const remittanceUnlock = '/remittance-unlock';
  static const remittanceEditProfile = '/remittance-edit-profile';
  static const remittanceHelp = '/remittance-help';
  static const legalTerms = '/legal/terms';
  static const legalPrivacy = '/legal/privacy';
  static const legalMentions = '/legal/mentions';
  static const cashIn = '/cash-in';
  static const agentCashInScan = '/agent-cash-in-scan';
  static const cashOut = '/cash-out';
  static const agentCashOutScan = '/agent-cash-out-scan';
  static const scanQr = '/scan-qr';
  static const merchantPay = '/merchant-pay';
  static const history = '/history';
  static const profile = '/profile';
  static const kyc = '/kyc';
  static const notifications = '/notifications';
  static const backofficeAccess = '/backoffice/access';

  // Backoffice
  static const backofficeDashboard = '/backoffice/dashboard';
  static const backofficeUsers = '/backoffice/users';
  static const backofficeTransactions = '/backoffice/transactions';
  static const backofficeAgents = '/backoffice/agents';
  static const backofficeMerchants = '/backoffice/merchants';
  static const backofficeAudit = '/backoffice/audit';
  static const backofficeKyc = '/backoffice/kyc';
  static const backofficeDisputes = '/backoffice/disputes';
  static const backofficeDisputeDetail = '/backoffice/disputes/:id';
  static const reportDispute = '/dispute/report';
  static const agentCommission = '/agent-commission';
  static const merchantSales = '/merchant-sales';
}

bool isBackofficeRole(UserRole role) {
  return role == UserRole.support || role == UserRole.admin;
}

bool isWalletRole(UserRole role) {
  return role == UserRole.client ||
      role == UserRole.agent ||
      role == UserRole.merchant;
}

String defaultRouteForUser(UserModel? user) {
  return defaultRouteForResolvedAuth(user);
}

String defaultRouteForResolvedAuth(
  UserModel? user, {
  bool requiresKycSubmission = false,
}) {
  if (user == null) {
    return AppRoutes.login;
  }

  if (requiresKycSubmission && isWalletRole(user.role)) {
    return '${AppRoutes.kyc}?source=onboarding';
  }

  if (user.role == UserRole.admin) {
    return AppRoutes.backofficeAccess;
  }

  if (user.role == UserRole.support) {
    return AppRoutes.backofficeAccess;
  }

  // Pivot 100% remittance : tous les utilisateurs opérationnels arrivent sur
  // l'accueil des transferts internationaux.
  return AppRoutes.remittanceHome;
}
