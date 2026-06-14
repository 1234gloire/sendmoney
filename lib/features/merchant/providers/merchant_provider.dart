import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/merchant_model.dart';
import '../../../core/services/supabase_service.dart';
import '../../auth/providers/auth_provider.dart';

class MerchantState {
  static const _unset = Object();

  final MerchantModel? merchant;
  final bool isLoading;
  final String? error;

  const MerchantState({this.merchant, this.isLoading = false, this.error});

  MerchantState copyWith({
    Object? merchant = _unset,
    bool? isLoading,
    Object? error = _unset,
  }) {
    return MerchantState(
      merchant: identical(merchant, _unset)
          ? this.merchant
          : merchant as MerchantModel?,
      isLoading: isLoading ?? this.isLoading,
      error: identical(error, _unset) ? this.error : error as String?,
    );
  }
}

class MerchantNotifier extends StateNotifier<MerchantState> {
  final String? _sessionUserId;
  int _loadRequestId = 0;
  bool _isDisposed = false;

  MerchantNotifier(this._sessionUserId) : super(const MerchantState()) {
    if (_sessionUserId != null) {
      load();
    }
  }

  Future<void> load() async {
    final userId =
        _sessionUserId ?? SupabaseService.client.auth.currentUser?.id;
    if (userId == null) {
      state = const MerchantState();
      return;
    }

    final requestId = ++_loadRequestId;

    state = state.copyWith(isLoading: true, merchant: null, error: null);
    try {
      final rows = await SupabaseService.client
          .from('merchants')
          .select()
          .eq('user_id', userId)
          .limit(1);

      if (rows.isEmpty) {
        if (!_canApplyResult(requestId)) return;
        state = state.copyWith(
          isLoading: false,
          merchant: null,
          error: 'Fiche marchand introuvable',
        );
        return;
      }

      if (!_canApplyResult(requestId)) return;

      state = state.copyWith(
        isLoading: false,
        merchant: MerchantModel.fromJson(rows.first),
        error: null,
      );
    } catch (_) {
      if (!_canApplyResult(requestId)) return;
      state = state.copyWith(
        isLoading: false,
        error: 'Impossible de charger les informations marchand',
      );
    }
  }

  bool _canApplyResult(int requestId) {
    return !_isDisposed && requestId == _loadRequestId;
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  Future<void> refresh() => load();
}

final merchantProvider = StateNotifierProvider<MerchantNotifier, MerchantState>(
  (ref) {
    final sessionUserId = ref.watch(
      authProvider.select((state) => state.user?.id),
    );
    return MerchantNotifier(sessionUserId);
  },
);
