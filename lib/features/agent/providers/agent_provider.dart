import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/supabase_service.dart';
import '../../auth/providers/auth_provider.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MODEL
// ─────────────────────────────────────────────────────────────────────────────

class AgentModel {
  final String id;
  final String userId;
  final String shopName;
  final String? phone;
  final String? district;
  final String? address;
  final String status; // pending | approved | suspended
  final bool isActive;
  final double commissionBalance;
  final double commissionRate; // ex: 0.5 = 0.5%
  final DateTime createdAt;

  const AgentModel({
    required this.id,
    required this.userId,
    required this.shopName,
    required this.status,
    required this.isActive,
    required this.commissionBalance,
    required this.commissionRate,
    required this.createdAt,
    this.phone,
    this.district,
    this.address,
  });

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isSuspended => status == 'suspended';

  factory AgentModel.fromJson(Map<String, dynamic> j) {
    final rawCommissionRate = (j['commission_rate'] as num?)?.toDouble();

    return AgentModel(
      id: j['id'] as String,
      userId: j['user_id'] as String,
      shopName: j['shop_name'] as String? ?? 'Ma boutique',
      phone: j['phone'] as String?,
      district: j['district'] as String?,
      address: j['address'] as String?,
      status: j['status'] as String? ?? 'pending',
      isActive: j['is_active'] as bool? ?? true,
      commissionBalance: (j['commission_balance'] as num?)?.toDouble() ?? 0,
      commissionRate: rawCommissionRate == null || rawCommissionRate <= 0
          ? 0.5
          : rawCommissionRate,
      createdAt: DateTime.parse(j['created_at'] as String),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// STATE
// ─────────────────────────────────────────────────────────────────────────────

class AgentState {
  static const _unset = Object();

  final AgentModel? agent;
  final String?
  kycStatus; // pending | approved | rejected | null (not submitted)
  final bool isLoading;
  final String? error;

  const AgentState({
    this.agent,
    this.kycStatus,
    this.isLoading = false,
    this.error,
  });

  AgentState copyWith({
    Object? agent = _unset,
    Object? kycStatus = _unset,
    bool? isLoading,
    Object? error = _unset,
  }) {
    return AgentState(
      agent: identical(agent, _unset) ? this.agent : agent as AgentModel?,
      kycStatus: identical(kycStatus, _unset)
          ? this.kycStatus
          : kycStatus as String?,
      isLoading: isLoading ?? this.isLoading,
      error: identical(error, _unset) ? this.error : error as String?,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// NOTIFIER
// ─────────────────────────────────────────────────────────────────────────────

class AgentNotifier extends StateNotifier<AgentState> {
  final String? _sessionUserId;
  int _loadRequestId = 0;
  bool _isDisposed = false;

  AgentNotifier(this._sessionUserId) : super(const AgentState()) {
    if (_sessionUserId != null) {
      load();
    }
  }

  Future<void> load() async {
    final userId =
        _sessionUserId ?? SupabaseService.client.auth.currentUser?.id;
    if (userId == null) {
      state = const AgentState();
      return;
    }

    final requestId = ++_loadRequestId;
    state = state.copyWith(isLoading: true, agent: null, error: null);

    try {
      // Load agent row
      final rows = await SupabaseService.client
          .from('agents')
          .select()
          .eq('user_id', userId)
          .limit(1);

      if (!_canApplyResult(requestId)) return;

      if (rows.isEmpty) {
        state = state.copyWith(
          isLoading: false,
          agent: null,
          error: 'Fiche agent introuvable',
        );
        return;
      }

      // Load latest KYC document status
      String? kycStatus;
      try {
        final kyc = await SupabaseService.client
            .from('kyc_documents')
            .select('status')
            .eq('user_id', userId)
            .order('created_at', ascending: false)
            .limit(1);

        if (kyc.isNotEmpty) {
          kycStatus = kyc.first['status'] as String?;
        }
      } catch (_) {
        // KYC load failure is non-fatal
      }

      if (!_canApplyResult(requestId)) return;

      state = state.copyWith(
        isLoading: false,
        agent: AgentModel.fromJson(Map<String, dynamic>.from(rows.first)),
        kycStatus: kycStatus,
        error: null,
      );
    } catch (_) {
      if (!_canApplyResult(requestId)) return;
      state = state.copyWith(
        isLoading: false,
        error: 'Impossible de charger le profil agent',
      );
    }
  }

  bool _canApplyResult(int requestId) =>
      !_isDisposed && requestId == _loadRequestId;

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  Future<void> refresh() => load();
}

// ─────────────────────────────────────────────────────────────────────────────
// PROVIDER
// ─────────────────────────────────────────────────────────────────────────────

final agentProvider = StateNotifierProvider<AgentNotifier, AgentState>((ref) {
  final sessionUserId = ref.watch(authProvider.select((s) => s.user?.id));
  return AgentNotifier(sessionUserId);
});
