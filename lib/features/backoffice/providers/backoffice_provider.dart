import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/supabase_service.dart';

String _normalizeAgentStatus(String? raw) {
  final status = (raw ?? '').trim().toLowerCase();
  switch (status) {
    case 'approved':
    case 'rejected':
      return status;
    case 'pending':
    default:
      return 'pending';
  }
}

String _normalizeMerchantStatus(String? raw, {required bool isActive}) {
  final status = (raw ?? '').trim().toLowerCase();
  switch (status) {
    case 'approved':
    case 'rejected':
    case 'suspended':
    case 'pending':
      return status;
    default:
      return isActive ? 'approved' : 'pending';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────

class DashboardStats {
  final int totalUsers;
  final int activeUsers;
  final int frozenWallets;
  final int newUsersToday;
  final int totalAgents;
  final int activeAgents;
  final int pendingAgents;
  final int totalMerchants;
  final int activeMerchants;
  final int pendingMerchants;
  final int todayTxCount;
  final double todayVolume;
  final double todayFees;
  final int todayFailed;
  final int todayTransfer;
  final int todayDeposit;
  final int todayCashout;
  final int todayPayment;
  final double totalVolume;
  final double totalFees;

  const DashboardStats({
    required this.totalUsers,
    required this.activeUsers,
    required this.frozenWallets,
    required this.newUsersToday,
    required this.totalAgents,
    required this.activeAgents,
    required this.pendingAgents,
    required this.totalMerchants,
    required this.activeMerchants,
    required this.pendingMerchants,
    required this.todayTxCount,
    required this.todayVolume,
    required this.todayFees,
    required this.todayFailed,
    required this.todayTransfer,
    required this.todayDeposit,
    required this.todayCashout,
    required this.todayPayment,
    required this.totalVolume,
    required this.totalFees,
  });

  factory DashboardStats.fromJson(Map<String, dynamic> j) {
    final u = (j['users'] as Map<String, dynamic>?) ?? {};
    final a = (j['agents'] as Map<String, dynamic>?) ?? {};
    final m = (j['merchants'] as Map<String, dynamic>?) ?? {};
    final t = (j['transactions'] as Map<String, dynamic>?) ?? {};
    return DashboardStats(
      totalUsers: u['total'] as int? ?? 0,
      activeUsers: u['active'] as int? ?? 0,
      frozenWallets: u['frozen_wallets'] as int? ?? 0,
      newUsersToday: u['new_today'] as int? ?? 0,
      totalAgents: a['total'] as int? ?? 0,
      activeAgents: a['active'] as int? ?? 0,
      pendingAgents: a['pending'] as int? ?? 0,
      totalMerchants: m['total'] as int? ?? 0,
      activeMerchants: m['active'] as int? ?? 0,
      pendingMerchants: m['pending'] as int? ?? 0,
      todayTxCount: t['today_count'] as int? ?? 0,
      todayVolume: (t['today_volume'] as num?)?.toDouble() ?? 0,
      todayFees: (t['today_fees'] as num?)?.toDouble() ?? 0,
      todayFailed: t['today_failed'] as int? ?? 0,
      todayTransfer: t['today_transfer'] as int? ?? 0,
      todayDeposit: t['today_deposit'] as int? ?? 0,
      todayCashout: t['today_cashout'] as int? ?? 0,
      todayPayment: t['today_payment'] as int? ?? 0,
      totalVolume: (t['total_volume'] as num?)?.toDouble() ?? 0,
      totalFees: (t['total_fees'] as num?)?.toDouble() ?? 0,
    );
  }
}

class BoUserEntry {
  final String id;
  final String fullName;
  final String phone;
  final String role;
  final String kycTier;
  final String status;
  final DateTime createdAt;
  final double balance;
  final bool isFrozen;
  final String currency;

  const BoUserEntry({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.role,
    required this.kycTier,
    required this.status,
    required this.createdAt,
    required this.balance,
    required this.isFrozen,
    required this.currency,
  });

  factory BoUserEntry.fromJson(Map<String, dynamic> j) => BoUserEntry(
    id: j['id'] as String,
    fullName: j['full_name'] as String? ?? '',
    phone: j['phone'] as String? ?? '',
    role: j['role'] as String? ?? 'user',
    kycTier: j['kyc_tier'] as String? ?? 'tier0',
    status: j['status'] as String? ?? 'active',
    createdAt: DateTime.parse(j['created_at'] as String),
    balance: (j['balance'] as num?)?.toDouble() ?? 0,
    isFrozen: j['is_frozen'] as bool? ?? false,
    currency: j['currency'] as String? ?? 'XAF',
  );
}

class BoTxEntry {
  final String id;
  final String reference;
  final String type;
  final String status;
  final double amount;
  final double fees;
  final String currency;
  final String? description;
  final DateTime createdAt;
  final String? senderName;
  final String? senderPhone;
  final String? receiverName;
  final String? receiverPhone;

  const BoTxEntry({
    required this.id,
    required this.reference,
    required this.type,
    required this.status,
    required this.amount,
    required this.fees,
    required this.currency,
    required this.createdAt,
    this.description,
    this.senderName,
    this.senderPhone,
    this.receiverName,
    this.receiverPhone,
  });

  factory BoTxEntry.fromJson(Map<String, dynamic> j) => BoTxEntry(
    id: j['id'] as String,
    reference: j['reference'] as String? ?? '',
    type: j['type'] as String? ?? '',
    status: j['status'] as String? ?? '',
    amount: (j['amount'] as num?)?.toDouble() ?? 0,
    fees: (j['fees'] as num?)?.toDouble() ?? 0,
    currency: j['currency'] as String? ?? 'XAF',
    description: j['description'] as String?,
    createdAt: DateTime.parse(j['created_at'] as String),
    senderName: j['sender_name'] as String?,
    senderPhone: j['sender_phone'] as String?,
    receiverName: j['receiver_name'] as String?,
    receiverPhone: j['receiver_phone'] as String?,
  );
}

class BoAgentEntry {
  final String id;
  final String userId;
  final String fullName;
  final String phone;
  final String shopName;
  final String? district;
  final String? address;
  final String status;
  final bool isActive;
  final String? kycStatus;
  final double commissionBalance;
  final double commissionRate;
  final double balance;
  final DateTime createdAt;

  const BoAgentEntry({
    required this.id,
    required this.userId,
    required this.fullName,
    required this.phone,
    required this.shopName,
    this.district,
    this.address,
    required this.status,
    required this.isActive,
    this.kycStatus,
    required this.commissionBalance,
    required this.commissionRate,
    required this.balance,
    required this.createdAt,
  });

  factory BoAgentEntry.fromJson(Map<String, dynamic> j) => BoAgentEntry(
    id: j['id'] as String,
    userId: j['user_id'] as String,
    fullName: j['full_name'] as String? ?? '',
    phone: j['phone'] as String? ?? '',
    shopName: j['shop_name'] as String? ?? '',
    district: j['district'] as String?,
    address: j['address'] as String?,
    status: _normalizeAgentStatus(j['status'] as String?),
    isActive: j['is_active'] as bool? ?? false,
    kycStatus: j['kyc_status'] as String?,
    commissionBalance: (j['commission_balance'] as num?)?.toDouble() ?? 0,
    commissionRate: (j['commission_rate'] as num?)?.toDouble() ?? 0.5,
    balance: (j['balance'] as num?)?.toDouble() ?? 0,
    createdAt: DateTime.parse(j['created_at'] as String),
  );
}

class BoMerchantEntry {
  final String id;
  final String userId;
  final String fullName;
  final String phone;
  final String businessName;
  final String? category;
  final String? publicCode;
  final String? qrCode;
  final String status;
  final double commissionRate;
  final bool isActive;
  final String? kycStatus;
  final double balance;
  final DateTime createdAt;

  const BoMerchantEntry({
    required this.id,
    required this.userId,
    required this.fullName,
    required this.phone,
    required this.businessName,
    this.category,
    this.publicCode,
    this.qrCode,
    required this.status,
    required this.commissionRate,
    required this.isActive,
    this.kycStatus,
    required this.balance,
    required this.createdAt,
  });

  String get displayCode {
    final code = publicCode?.trim();
    if (code != null && code.isNotEmpty) return code;
    return qrCode?.trim() ?? '';
  }

  factory BoMerchantEntry.fromJson(Map<String, dynamic> j) => BoMerchantEntry(
    id: j['id'] as String,
    userId: j['user_id'] as String,
    fullName: j['full_name'] as String? ?? '',
    phone: j['phone'] as String? ?? '',
    businessName: j['business_name'] as String? ?? '',
    category: j['category'] as String?,
    publicCode: j['public_code'] as String?,
    qrCode: j['qr_code'] as String?,
    status: _normalizeMerchantStatus(
      j['status'] as String?,
      isActive: j['is_active'] as bool? ?? false,
    ),
    commissionRate: (j['commission_rate'] as num?)?.toDouble() ?? 0.5,
    isActive: j['is_active'] as bool? ?? false,
    kycStatus: j['kyc_status'] as String?,
    balance: (j['balance'] as num?)?.toDouble() ?? 0,
    createdAt: DateTime.parse(j['created_at'] as String),
  );
}

class BoAuditEntry {
  final int id;
  final String action;
  final String entityType;
  final String? entityId;
  final Map<String, dynamic> metadata;
  final DateTime createdAt;
  final String? actorName;
  final String? actorRole;
  final String? targetName;

  const BoAuditEntry({
    required this.id,
    required this.action,
    required this.entityType,
    this.entityId,
    required this.metadata,
    required this.createdAt,
    this.actorName,
    this.actorRole,
    this.targetName,
  });

  factory BoAuditEntry.fromJson(Map<String, dynamic> j) => BoAuditEntry(
    id: j['id'] as int,
    action: j['action'] as String? ?? '',
    entityType: j['entity_type'] as String? ?? '',
    entityId: j['entity_id'] as String?,
    metadata: (j['metadata'] as Map<String, dynamic>?) ?? {},
    createdAt: DateTime.parse(j['created_at'] as String),
    actorName: j['actor_name'] as String?,
    actorRole: j['actor_role'] as String?,
    targetName: j['target_name'] as String?,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// GENERIC PAGINATED STATE
// ─────────────────────────────────────────────────────────────────────────────

class PagedState<T> {
  final List<T> items;
  final int total;
  final int page;
  final int limit;
  final bool isLoading;
  final String? error;
  final String? actionError;

  const PagedState({
    this.items = const [],
    this.total = 0,
    this.page = 1,
    this.limit = 20,
    this.isLoading = false,
    this.error,
    this.actionError,
  });

  int get totalPages => (total / limit).ceil();
  bool get hasPrev => page > 1;
  bool get hasNext => page < totalPages;

  PagedState<T> copyWith({
    List<T>? items,
    int? total,
    int? page,
    int? limit,
    bool? isLoading,
    String? error,
    String? actionError,
    bool clearError = false,
    bool clearActionError = false,
  }) {
    return PagedState<T>(
      items: items ?? this.items,
      total: total ?? this.total,
      page: page ?? this.page,
      limit: limit ?? this.limit,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : error ?? this.error,
      actionError: clearActionError ? null : actionError ?? this.actionError,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DASHBOARD PROVIDER
// ─────────────────────────────────────────────────────────────────────────────

class DashboardState {
  final DashboardStats? stats;
  final bool isLoading;
  final String? error;

  const DashboardState({this.stats, this.isLoading = false, this.error});

  DashboardState copyWith({
    DashboardStats? stats,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) {
    return DashboardState(
      stats: stats ?? this.stats,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : error ?? this.error,
    );
  }
}

class DashboardNotifier extends StateNotifier<DashboardState> {
  DashboardNotifier() : super(const DashboardState()) {
    load();
  }

  Future<void> load() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final result = await SupabaseService.client.rpc(
        'admin_get_dashboard_stats',
      );
      state = state.copyWith(
        isLoading: false,
        stats: DashboardStats.fromJson(result as Map<String, dynamic>),
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: _msg(e));
    }
  }
}

final dashboardProvider =
    StateNotifierProvider<DashboardNotifier, DashboardState>(
      (_) => DashboardNotifier(),
    );

// ─────────────────────────────────────────────────────────────────────────────
// USERS PROVIDER
// ─────────────────────────────────────────────────────────────────────────────

class BoUsersNotifier extends StateNotifier<PagedState<BoUserEntry>> {
  BoUsersNotifier() : super(const PagedState()) {
    load();
  }

  String _search = '';
  String? _role;
  String? _status;

  void setFilters({String? search, String? role, String? status}) {
    _search = search ?? _search;
    _role = role;
    _status = status;
    load(page: 1);
  }

  Future<void> load({int? page}) async {
    final p = page ?? state.page;
    state = state.copyWith(isLoading: true, clearError: true, page: p);
    try {
      final result = await SupabaseService.client.rpc(
        'support_search_users',
        params: {
          'p_query': _search,
          'p_page': p,
          'p_limit': state.limit,
          if (_role != null) 'p_role': _role,
          if (_status != null) 'p_status': _status,
        },
      );
      final data = result as Map<String, dynamic>;
      final items = (data['data'] as List? ?? [])
          .map((e) => BoUserEntry.fromJson(e as Map<String, dynamic>))
          .toList();
      state = state.copyWith(
        items: items,
        total: data['total'] as int? ?? 0,
        page: data['page'] as int? ?? p,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: _msg(e));
    }
  }

  Future<bool> freezeWallet(String userId, String reason) async {
    state = state.copyWith(clearActionError: true);
    try {
      await SupabaseService.client.rpc(
        'support_freeze_wallet',
        params: {'p_user_id': userId, 'p_reason': reason},
      );
      await load();
      return true;
    } catch (e) {
      state = state.copyWith(actionError: _msg(e));
      return false;
    }
  }

  Future<bool> unfreezeWallet(String userId, String reason) async {
    state = state.copyWith(clearActionError: true);
    try {
      await SupabaseService.client.rpc(
        'support_unfreeze_wallet',
        params: {'p_user_id': userId, 'p_reason': reason},
      );
      await load();
      return true;
    } catch (e) {
      state = state.copyWith(actionError: _msg(e));
      return false;
    }
  }

  Future<bool> updateStatus(
    String userId,
    String newStatus,
    String reason,
  ) async {
    state = state.copyWith(clearActionError: true);
    try {
      await SupabaseService.client.rpc(
        'admin_update_user_status',
        params: {
          'p_user_id': userId,
          'p_new_status': newStatus,
          'p_reason': reason,
        },
      );
      await load();
      return true;
    } catch (e) {
      state = state.copyWith(actionError: _msg(e));
      return false;
    }
  }

  Future<bool> updateRole(String userId, String newRole, String reason) async {
    state = state.copyWith(clearActionError: true);
    try {
      await SupabaseService.client.rpc(
        'admin_update_user_role',
        params: {
          'p_user_id': userId,
          'p_new_role': newRole,
          'p_reason': reason,
        },
      );
      await load();
      return true;
    } catch (e) {
      state = state.copyWith(actionError: _msg(e));
      return false;
    }
  }
}

final boUsersProvider =
    StateNotifierProvider<BoUsersNotifier, PagedState<BoUserEntry>>(
      (_) => BoUsersNotifier(),
    );

// ─────────────────────────────────────────────────────────────────────────────
// USER DETAIL PROVIDER
// ─────────────────────────────────────────────────────────────────────────────

class BoUserDetailState {
  final Map<String, dynamic>? data;
  final bool isLoading;
  final String? error;
  final String? actionError;

  const BoUserDetailState({
    this.data,
    this.isLoading = false,
    this.error,
    this.actionError,
  });

  BoUserDetailState copyWith({
    Map<String, dynamic>? data,
    bool? isLoading,
    String? error,
    String? actionError,
    bool clearError = false,
    bool clearActionError = false,
  }) {
    return BoUserDetailState(
      data: data ?? this.data,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : error ?? this.error,
      actionError: clearActionError ? null : actionError ?? this.actionError,
    );
  }
}

class BoUserDetailNotifier extends StateNotifier<BoUserDetailState> {
  final String userId;

  BoUserDetailNotifier(this.userId) : super(const BoUserDetailState()) {
    load();
  }

  Future<void> load() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final result = await SupabaseService.client.rpc(
        'support_get_user_details',
        params: {'p_user_id': userId},
      );
      state = state.copyWith(
        isLoading: false,
        data: result as Map<String, dynamic>,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: _msg(e));
    }
  }

  Future<bool> freezeWallet(String reason) async {
    try {
      await SupabaseService.client.rpc(
        'support_freeze_wallet',
        params: {'p_user_id': userId, 'p_reason': reason},
      );
      await load();
      return true;
    } catch (e) {
      state = state.copyWith(actionError: _msg(e));
      return false;
    }
  }

  Future<bool> unfreezeWallet(String reason) async {
    try {
      await SupabaseService.client.rpc(
        'support_unfreeze_wallet',
        params: {'p_user_id': userId, 'p_reason': reason},
      );
      await load();
      return true;
    } catch (e) {
      state = state.copyWith(actionError: _msg(e));
      return false;
    }
  }

  Future<bool> updateStatus(String newStatus, String reason) async {
    try {
      await SupabaseService.client.rpc(
        'admin_update_user_status',
        params: {
          'p_user_id': userId,
          'p_new_status': newStatus,
          'p_reason': reason,
        },
      );
      await load();
      return true;
    } catch (e) {
      state = state.copyWith(actionError: _msg(e));
      return false;
    }
  }

  Future<bool> updateRole(String newRole, String reason) async {
    try {
      await SupabaseService.client.rpc(
        'admin_update_user_role',
        params: {
          'p_user_id': userId,
          'p_new_role': newRole,
          'p_reason': reason,
        },
      );
      await load();
      return true;
    } catch (e) {
      state = state.copyWith(actionError: _msg(e));
      return false;
    }
  }

  Future<bool> adjustBalance(double amount, String reason) async {
    try {
      await SupabaseService.client.rpc(
        'admin_adjust_wallet_balance',
        params: {'p_user_id': userId, 'p_amount': amount, 'p_reason': reason},
      );
      await load();
      return true;
    } catch (e) {
      state = state.copyWith(actionError: _msg(e));
      return false;
    }
  }
}

final boUserDetailProvider = StateNotifierProvider.autoDispose
    .family<BoUserDetailNotifier, BoUserDetailState, String>(
      (_, userId) => BoUserDetailNotifier(userId),
    );

// ─────────────────────────────────────────────────────────────────────────────
// TRANSACTIONS PROVIDER
// ─────────────────────────────────────────────────────────────────────────────

class BoTransactionsNotifier extends StateNotifier<PagedState<BoTxEntry>> {
  BoTransactionsNotifier() : super(const PagedState()) {
    load();
  }

  String? _type;
  String? _status;
  String? _userId;
  DateTime? _dateFrom;
  DateTime? _dateTo;

  void setFilters({
    String? type,
    String? status,
    String? userId,
    DateTime? dateFrom,
    DateTime? dateTo,
  }) {
    _type = type;
    _status = status;
    _userId = userId;
    _dateFrom = dateFrom;
    _dateTo = dateTo;
    load(page: 1);
  }

  Future<void> load({int? page}) async {
    final p = page ?? state.page;
    state = state.copyWith(isLoading: true, clearError: true, page: p);
    try {
      final result = await SupabaseService.client.rpc(
        'support_list_transactions',
        params: {
          'p_page': p,
          'p_limit': state.limit,
          if (_type != null) 'p_type': _type,
          if (_status != null) 'p_status': _status,
          if (_userId != null) 'p_user_id': _userId,
          if (_dateFrom != null)
            'p_date_from': _dateFrom!.toUtc().toIso8601String(),
          if (_dateTo != null) 'p_date_to': _dateTo!.toUtc().toIso8601String(),
        },
      );
      final data = result as Map<String, dynamic>;
      final items = (data['data'] as List? ?? [])
          .map((e) => BoTxEntry.fromJson(e as Map<String, dynamic>))
          .toList();
      state = state.copyWith(
        items: items,
        total: data['total'] as int? ?? 0,
        page: data['page'] as int? ?? p,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: _msg(e));
    }
  }
}

final boTransactionsProvider =
    StateNotifierProvider<BoTransactionsNotifier, PagedState<BoTxEntry>>(
      (_) => BoTransactionsNotifier(),
    );

// ─────────────────────────────────────────────────────────────────────────────
// AGENTS PROVIDER
// ─────────────────────────────────────────────────────────────────────────────

class BoAgentsNotifier extends StateNotifier<PagedState<BoAgentEntry>> {
  BoAgentsNotifier() : super(const PagedState()) {
    load();
  }

  String? _status;
  bool? _isActive;

  void setFilters({String? status, bool? isActive}) {
    _status = status;
    _isActive = isActive;
    load(page: 1);
  }

  Future<void> load({int? page}) async {
    final p = page ?? state.page;
    state = state.copyWith(isLoading: true, clearError: true, page: p);
    try {
      final result = await SupabaseService.client.rpc(
        'admin_list_agents',
        params: {
          'p_page': p,
          'p_limit': state.limit,
          if (_status != null) 'p_status': _status,
          if (_isActive != null) 'p_is_active': _isActive,
        },
      );
      final data = result as Map<String, dynamic>;
      final items = (data['data'] as List? ?? [])
          .map((e) => BoAgentEntry.fromJson(e as Map<String, dynamic>))
          .toList();
      state = state.copyWith(
        items: items,
        total: data['total'] as int? ?? 0,
        page: data['page'] as int? ?? p,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: _msg(e));
    }
  }

  Future<bool> updateStatus(
    String agentId,
    String status,
    bool isActive,
    String reason,
  ) async {
    state = state.copyWith(clearActionError: true);
    try {
      await SupabaseService.client.rpc(
        'admin_update_agent_status',
        params: {
          'p_agent_id': agentId,
          'p_status': status,
          'p_is_active': isActive,
          'p_reason': reason,
        },
      );
      await load();
      return true;
    } catch (e) {
      state = state.copyWith(actionError: _msg(e));
      return false;
    }
  }

  Future<bool> updateCommission(
    String agentId,
    double rate,
    String reason,
  ) async {
    state = state.copyWith(clearActionError: true);
    try {
      await SupabaseService.client.rpc(
        'admin_update_agent_commission',
        params: {
          'p_agent_id': agentId,
          'p_commission_rate': rate,
          'p_reason': reason,
        },
      );
      await load();
      return true;
    } catch (e) {
      state = state.copyWith(actionError: _msg(e));
      return false;
    }
  }
}

final boAgentsProvider =
    StateNotifierProvider<BoAgentsNotifier, PagedState<BoAgentEntry>>(
      (_) => BoAgentsNotifier(),
    );

// ─────────────────────────────────────────────────────────────────────────────
// MERCHANTS PROVIDER
// ─────────────────────────────────────────────────────────────────────────────

class BoMerchantsNotifier extends StateNotifier<PagedState<BoMerchantEntry>> {
  BoMerchantsNotifier() : super(const PagedState()) {
    load();
  }

  String _search = '';
  String? _status;
  bool? _isActive;

  void setFilters({String? search, String? status, bool? isActive}) {
    _search = search ?? _search;
    _status = status;
    _isActive = isActive;
    load(page: 1);
  }

  Future<void> load({int? page}) async {
    final p = page ?? state.page;
    state = state.copyWith(isLoading: true, clearError: true, page: p);
    try {
      final result = await SupabaseService.client.rpc(
        'admin_list_merchants',
        params: {
          'p_page': p,
          'p_limit': state.limit,
          'p_search': _search,
          if (_status != null) 'p_status': _status,
          if (_isActive != null) 'p_is_active': _isActive,
        },
      );
      final data = result as Map<String, dynamic>;
      final items = (data['data'] as List? ?? [])
          .map((e) => BoMerchantEntry.fromJson(e as Map<String, dynamic>))
          .toList();
      state = state.copyWith(
        items: items,
        total: data['total'] as int? ?? 0,
        page: data['page'] as int? ?? p,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: _msg(e));
    }
  }

  Future<bool> updateStatus(
    String merchantId,
    String status,
    bool isActive,
    String reason,
  ) async {
    state = state.copyWith(clearActionError: true);
    try {
      await SupabaseService.client.rpc(
        'admin_update_merchant_status',
        params: {
          'p_merchant_id': merchantId,
          'p_status': status,
          'p_is_active': isActive,
          'p_reason': reason,
        },
      );
      await load();
      return true;
    } catch (e) {
      state = state.copyWith(actionError: _msg(e));
      return false;
    }
  }

  Future<bool> updateCommission(
    String merchantId,
    double rate,
    String reason,
  ) async {
    state = state.copyWith(clearActionError: true);
    try {
      await SupabaseService.client.rpc(
        'admin_update_merchant_commission',
        params: {
          'p_merchant_id': merchantId,
          'p_commission_rate': rate,
          'p_reason': reason,
        },
      );
      await load();
      return true;
    } catch (e) {
      state = state.copyWith(actionError: _msg(e));
      return false;
    }
  }
}

final boMerchantsProvider =
    StateNotifierProvider<BoMerchantsNotifier, PagedState<BoMerchantEntry>>(
      (_) => BoMerchantsNotifier(),
    );

// ─────────────────────────────────────────────────────────────────────────────
// KYC PROVIDER
// ─────────────────────────────────────────────────────────────────────────────

class BoKycEntry {
  final String id;
  final String userId;
  final String userFullName;
  final String userPhone;
  final String currentKycTier;
  final String documentType;
  final String? documentNumber;
  final String filePath;
  final String status;
  final String? reviewedByName;
  final DateTime? reviewedAt;
  final Map<String, dynamic> metadata;
  final DateTime createdAt;

  const BoKycEntry({
    required this.id,
    required this.userId,
    required this.userFullName,
    required this.userPhone,
    required this.currentKycTier,
    required this.documentType,
    this.documentNumber,
    required this.filePath,
    required this.status,
    this.reviewedByName,
    this.reviewedAt,
    required this.metadata,
    required this.createdAt,
  });

  String? get rejectionReason => metadata['rejection_reason'] as String?;
  String? get originalFileName =>
      (metadata['original_file_name'] as String?)?.trim().isNotEmpty == true
      ? (metadata['original_file_name'] as String).trim()
      : null;

  factory BoKycEntry.fromJson(Map<String, dynamic> j) => BoKycEntry(
    id: j['id'] as String,
    userId: j['user_id'] as String,
    userFullName: j['user_full_name'] as String? ?? '',
    userPhone: j['user_phone'] as String? ?? '',
    currentKycTier: j['current_kyc_tier'] as String? ?? 'tier1',
    documentType: j['document_type'] as String? ?? '',
    documentNumber: j['document_number'] as String?,
    filePath: j['file_path'] as String? ?? '',
    status: j['status'] as String? ?? 'pending',
    reviewedByName: j['reviewed_by_name'] as String?,
    reviewedAt: j['reviewed_at'] != null
        ? DateTime.parse(j['reviewed_at'] as String)
        : null,
    metadata: (j['metadata'] as Map<String, dynamic>?) ?? {},
    createdAt: DateTime.parse(j['created_at'] as String),
  );
}

class BoKycNotifier extends StateNotifier<PagedState<BoKycEntry>> {
  BoKycNotifier() : super(const PagedState()) {
    load();
  }

  String? _status = 'pending';
  String? _userId;

  void setFilters({String? status, String? userId, bool resetStatus = false}) {
    _status = resetStatus ? null : (status ?? _status);
    _userId = userId;
    load(page: 1);
  }

  Future<void> load({int? page}) async {
    final p = page ?? state.page;
    state = state.copyWith(isLoading: true, clearError: true, page: p);
    try {
      final result = await SupabaseService.client.rpc(
        'admin_list_kyc_documents',
        params: {
          'p_page': p,
          'p_limit': state.limit,
          if (_status != null) 'p_status': _status,
          if (_userId != null) 'p_user_id': _userId,
        },
      );
      final data = result as Map<String, dynamic>;
      final items = (data['data'] as List? ?? [])
          .map((e) => BoKycEntry.fromJson(e as Map<String, dynamic>))
          .toList();
      state = state.copyWith(
        items: items,
        total: data['total'] as int? ?? 0,
        page: data['page'] as int? ?? p,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: _msg(e));
    }
  }

  Future<bool> reviewDocument(
    String docId,
    String action, {
    String? newTier,
    String? reason,
  }) async {
    state = state.copyWith(clearActionError: true);
    try {
      await SupabaseService.client.rpc(
        'admin_review_kyc_document',
        params: {
          'p_doc_id': docId,
          'p_action': action,
          if (newTier != null) 'p_new_tier': newTier,
          if (reason != null) 'p_reason': reason,
        },
      );
      await load();
      return true;
    } catch (e) {
      state = state.copyWith(actionError: _msg(e));
      return false;
    }
  }
}

final boKycProvider =
    StateNotifierProvider<BoKycNotifier, PagedState<BoKycEntry>>(
      (_) => BoKycNotifier(),
    );

// ─────────────────────────────────────────────────────────────────────────────
// AUDIT LOGS PROVIDER
// ─────────────────────────────────────────────────────────────────────────────

class BoAuditNotifier extends StateNotifier<PagedState<BoAuditEntry>> {
  BoAuditNotifier() : super(const PagedState(limit: 50)) {
    load();
  }

  String? _entityType;
  String? _action;

  void setFilters({String? entityType, String? action}) {
    _entityType = entityType;
    _action = action;
    load(page: 1);
  }

  Future<void> load({int? page}) async {
    final p = page ?? state.page;
    state = state.copyWith(isLoading: true, clearError: true, page: p);
    try {
      final result = await SupabaseService.client.rpc(
        'admin_get_audit_logs',
        params: {
          'p_page': p,
          'p_limit': state.limit,
          if (_entityType != null) 'p_entity_type': _entityType,
          if (_action != null) 'p_action': _action,
        },
      );
      final data = result as Map<String, dynamic>;
      final items = (data['data'] as List? ?? [])
          .map((e) => BoAuditEntry.fromJson(e as Map<String, dynamic>))
          .toList();
      state = state.copyWith(
        items: items,
        total: data['total'] as int? ?? 0,
        page: data['page'] as int? ?? p,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: _msg(e));
    }
  }
}

final boAuditProvider =
    StateNotifierProvider<BoAuditNotifier, PagedState<BoAuditEntry>>(
      (_) => BoAuditNotifier(),
    );

// ─────────────────────────────────────────────────────────────────────────────
// HELPER
// ─────────────────────────────────────────────────────────────────────────────

String _msg(Object e) {
  final s = e.toString();
  final start = s.indexOf(': ');
  return start >= 0 ? s.substring(start + 2) : s;
}
