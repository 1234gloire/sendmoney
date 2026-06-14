import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../providers/notifications_provider.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(notificationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (state.unreadCount > 0)
            TextButton(
              onPressed: () =>
                  ref.read(notificationsProvider.notifier).markAllRead(),
              child: const Text('Tout lire'),
            ),
        ],
      ),
      body: !state.isReady
          ? const Center(child: CircularProgressIndicator())
          : state.items.isEmpty
          ? const _EmptyState()
          : _NotificationList(items: state.items),
    );
  }
}

// ─── List ─────────────────────────────────────────────────────────────────────

class _NotificationList extends ConsumerWidget {
  final List<NotificationEntry> items;
  const _NotificationList({required this.items});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final grouped = _groupByDate(items);

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      itemCount: grouped.length,
      itemBuilder: (_, i) {
        final item = grouped[i];
        if (item is String) {
          return Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 8, left: 4),
            child: Text(
              item,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          );
        }
        final entry = item as NotificationEntry;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _NotificationTile(
            entry: entry,
            onTap: () =>
                ref.read(notificationsProvider.notifier).markRead(entry.id),
          ),
        );
      },
    );
  }

  List<dynamic> _groupByDate(List<NotificationEntry> entries) {
    final result = <dynamic>[];
    String? lastLabel;
    for (final e in entries) {
      final label = _dateLabel(e.createdAt);
      if (label != lastLabel) {
        result.add(label);
        lastLabel = label;
      }
      result.add(e);
    }
    return result;
  }

  String _dateLabel(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(DateTime(date.year, date.month, date.day)).inDays;
    if (diff == 0) return 'Aujourd\'hui';
    if (diff == 1) return 'Hier';
    if (diff <= 7) return 'Cette semaine';
    if (diff <= 30) return 'Ce mois';
    return 'Plus ancien';
  }
}

// ─── Tile ─────────────────────────────────────────────────────────────────────

class _NotificationTile extends StatelessWidget {
  final NotificationEntry entry;
  final VoidCallback onTap;

  const _NotificationTile({required this.entry, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = _color(entry.type);
    final icon = _icon(entry.type);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Ink(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: entry.isRead ? AppColors.surface : AppColors.primary.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: entry.isRead ? AppColors.divider : AppColors.primary.withValues(alpha: 0.2),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: entry.isRead
                                ? FontWeight.w500
                                : FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      if (!entry.isRead)
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    entry.body,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    DateFormatter.formatRelative(entry.createdAt),
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textHint,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _color(NotificationType type) {
    switch (type) {
      case NotificationType.moneyReceived:
        return AppColors.depositColor;
      case NotificationType.depositReceived:
        return AppColors.success;
      case NotificationType.merchantPaymentReceived:
        return AppColors.paymentColor;
      case NotificationType.disputeResolved:
        return AppColors.success;
      case NotificationType.disputeRejected:
        return AppColors.error;
    }
  }

  IconData _icon(NotificationType type) {
    switch (type) {
      case NotificationType.moneyReceived:
        return Icons.south_west_rounded;
      case NotificationType.depositReceived:
        return Icons.add_circle_outline_rounded;
      case NotificationType.merchantPaymentReceived:
        return Icons.storefront_rounded;
      case NotificationType.disputeResolved:
        return Icons.check_circle_outline_rounded;
      case NotificationType.disputeRejected:
        return Icons.cancel_outlined;
    }
  }
}

// ─── Empty ────────────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.notifications_none_rounded,
            size: 64,
            color: AppColors.textHint,
          ),
          SizedBox(height: 16),
          Text(
            'Aucune notification',
            style: TextStyle(fontSize: 16, color: AppColors.textSecondary),
          ),
          SizedBox(height: 8),
          Text(
            'Vos notifications apparaitront ici',
            style: TextStyle(fontSize: 13, color: AppColors.textHint),
          ),
        ],
      ),
    );
  }
}
