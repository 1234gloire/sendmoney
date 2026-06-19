import 'package:flutter/material.dart';

import '../../../core/services/remittance_service.dart';
import '../../../core/utils/formatters.dart';
import '../data/remittance_status.dart';
import '../theme/remittance_theme.dart';
import 'remittance_detail_screen.dart';

class RemittanceHistoryScreen extends StatefulWidget {
  const RemittanceHistoryScreen({super.key});

  @override
  State<RemittanceHistoryScreen> createState() =>
      _RemittanceHistoryScreenState();
}

class _RemittanceHistoryScreenState extends State<RemittanceHistoryScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() {
    return RemittanceService.listMyRemittances(limit: 100, includeHidden: true);
  }

  Future<void> _refresh() async {
    final future = _load();
    setState(() {
      _future = future;
    });
    await future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: RemitColors.background,
      appBar: AppBar(
        backgroundColor: RemitColors.background,
        foregroundColor: RemitColors.textPrimary,
        elevation: 0,
        title: const Text('Historique'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: RemitColors.accent,
          onRefresh: _refresh,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: CircularProgressIndicator(color: RemitColors.accent),
                );
              }

              final items = snap.data ?? [];
              if (items.isEmpty) {
                return ListView(
                  padding: const EdgeInsets.only(top: 90),
                  children: const [
                    Icon(
                      Icons.history_rounded,
                      size: 54,
                      color: RemitColors.textHint,
                    ),
                    SizedBox(height: 14),
                    Center(
                      child: Text(
                        'Aucun transfert dans l’historique',
                        style: TextStyle(
                          color: RemitColors.textSecondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  return _HistoryTile(data: items[index]);
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  final Map<String, dynamic> data;

  const _HistoryTile({required this.data});

  @override
  Widget build(BuildContext context) {
    final status = (data['status'] as String?) ?? '';
    final recvAmount = (data['receive_amount'] as num?)?.toDouble() ?? 0;
    final recvCur = (data['receive_currency'] as String?) ?? '';
    final createdAt = DateTime.tryParse('${data['created_at'] ?? ''}');
    final name = [
      data['recipient_first_name'],
      data['recipient_last_name'],
    ].where((e) => e != null && '$e'.trim().isNotEmpty).join(' ');
    final phone = (data['recipient_phone'] as String?) ?? '';
    final statusUi = RemitStatusUi.of(status);

    return InkWell(
      borderRadius: RemitStyle.br,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => RemittanceDetailScreen(data: data)),
      ),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: RemitColors.surface,
          borderRadius: RemitStyle.br,
          border: Border.all(color: RemitColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: statusUi.color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(statusUi.icon, color: statusUi.color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.isEmpty ? phone : name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: RemitColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    createdAt == null
                        ? statusUi.label
                        : '${statusUi.label} · ${DateFormatter.formatDate(createdAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: statusUi.color),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${CurrencyFormatter.format(recvAmount)} $recvCur',
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: RemitColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
