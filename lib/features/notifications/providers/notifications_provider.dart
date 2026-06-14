import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/models/transaction_model.dart';
import '../../../core/utils/formatters.dart';
import '../../history/providers/history_provider.dart';
import '../../history/providers/my_disputes_provider.dart';

// ─── Model ───────────────────────────────────────────────────────────────────

enum NotificationType {
  moneyReceived,
  depositReceived,
  merchantPaymentReceived,
  disputeResolved,
  disputeRejected,
}

class NotificationEntry {
  final String id;
  final NotificationType type;
  final String title;
  final String body;
  final double amount;
  final DateTime createdAt;
  final bool isRead;

  const NotificationEntry({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.amount,
    required this.createdAt,
    required this.isRead,
  });

  NotificationEntry copyWith({bool? isRead}) {
    return NotificationEntry(
      id: id,
      type: type,
      title: title,
      body: body,
      amount: amount,
      createdAt: createdAt,
      isRead: isRead ?? this.isRead,
    );
  }
}

// ─── State ───────────────────────────────────────────────────────────────────

class NotificationsState {
  final List<NotificationEntry> items;
  final bool isReady;

  const NotificationsState({this.items = const [], this.isReady = false});

  int get unreadCount => items.where((n) => !n.isRead).length;

  NotificationsState copyWith({List<NotificationEntry>? items, bool? isReady}) {
    return NotificationsState(
      items: items ?? this.items,
      isReady: isReady ?? this.isReady,
    );
  }
}

// ─── Notifier ────────────────────────────────────────────────────────────────

class NotificationsNotifier extends StateNotifier<NotificationsState> {
  static const _keyPrefix = 'notif_read_';

  NotificationsNotifier() : super(const NotificationsState());

  Future<void> rebuild(
    List<TransactionModel> transactions,
    List<MyDisputeEntry> disputes,
  ) async {
    final prefs = await SharedPreferences.getInstance();

    final entries = <NotificationEntry>[];

    // Derive from received + successful transactions
    for (final tx in transactions) {
      if (tx.status != TransactionStatus.success) continue;
      if (tx.direction != TransactionDirection.received) continue;

      NotificationType? type;
      String title = '';
      String body = '';

      switch (tx.type) {
        case TransactionType.transfer:
          type = NotificationType.moneyReceived;
          title = 'Argent recu';
          final from = tx.senderName ?? tx.senderPhone ?? 'Inconnu';
          body = '+${CurrencyFormatter.format(tx.amount)} de $from';
          break;
        case TransactionType.deposit:
          type = NotificationType.depositReceived;
          title = 'Depot effectue';
          body = '+${CurrencyFormatter.format(tx.amount)} credites sur votre wallet';
          break;
        case TransactionType.merchantPayment:
          type = NotificationType.merchantPaymentReceived;
          title = 'Paiement recu';
          final from = tx.senderName ?? tx.senderPhone ?? 'Client';
          body = '+${CurrencyFormatter.format(tx.amount)} de $from';
          break;
        default:
          continue;
      }

      final id = tx.id;
      final isRead = prefs.getBool('$_keyPrefix$id') ?? false;
      entries.add(
        NotificationEntry(
          id: id,
          type: type,
          title: title,
          body: body,
          amount: tx.amount,
          createdAt: tx.createdAt,
          isRead: isRead,
        ),
      );
    }

    // Derive from terminal disputes
    for (final dispute in disputes) {
      if (!dispute.isTerminal) continue;

      NotificationType type;
      String title;
      String body;

      if (dispute.status == 'resolved' || dispute.status == 'reversed') {
        type = NotificationType.disputeResolved;
        title = 'Litige resolu';
        body = 'Votre litige a ete cloture favorablement.';
      } else {
        type = NotificationType.disputeRejected;
        title = 'Litige rejete';
        body = dispute.resolutionNote?.isNotEmpty == true
            ? dispute.resolutionNote!
            : 'Votre litige n a pas ete retenu.';
      }

      final id = 'dispute_${dispute.id}';
      final isRead = prefs.getBool('$_keyPrefix$id') ?? false;
      entries.add(
        NotificationEntry(
          id: id,
          type: type,
          title: title,
          body: body,
          amount: dispute.txAmount,
          createdAt: dispute.updatedAt,
          isRead: isRead,
        ),
      );
    }

    // Sort by date desc
    entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    state = state.copyWith(items: entries, isReady: true);
  }

  Future<void> markRead(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_keyPrefix$id', true);
    state = state.copyWith(
      items: state.items
          .map((n) => n.id == id ? n.copyWith(isRead: true) : n)
          .toList(),
    );
  }

  Future<void> markAllRead() async {
    final prefs = await SharedPreferences.getInstance();
    for (final n in state.items) {
      await prefs.setBool('$_keyPrefix${n.id}', true);
    }
    state = state.copyWith(
      items: state.items.map((n) => n.copyWith(isRead: true)).toList(),
    );
  }
}

// ─── Provider ────────────────────────────────────────────────────────────────

final notificationsProvider =
    StateNotifierProvider<NotificationsNotifier, NotificationsState>((ref) {
  final notifier = NotificationsNotifier();

  // Watch both providers and rebuild on change
  final historyState = ref.watch(historyProvider);
  final disputesState = ref.watch(myDisputesProvider);

  // Rebuild asynchronously when dependencies change
  Future.microtask(() {
    notifier.rebuild(historyState.transactions, disputesState.items);
  });

  return notifier;
});
