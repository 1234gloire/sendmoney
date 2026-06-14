import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/utils/formatters.dart';
import '../data/remittance_status.dart';
import '../theme/remittance_theme.dart';
import '../widgets/remittance_widgets.dart';

/// Détail d'un transfert : statut, bénéficiaire, montants, référence.
class RemittanceDetailScreen extends StatelessWidget {
  final Map<String, dynamic> data;
  const RemittanceDetailScreen({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final status = (data['status'] as String?) ?? '';
    final s = RemitStatusUi.of(status);
    final sendCur = (data['send_currency'] as String?) ?? '';
    final recvCur = (data['receive_currency'] as String?) ?? '';
    final reference = (data['reference'] as String?) ?? '';
    final name = [
      data['recipient_first_name'],
      data['recipient_last_name'],
    ].where((e) => e != null && '$e'.trim().isNotEmpty).join(' ');
    final phone = (data['recipient_phone'] as String?) ?? '';
    final createdAt = DateTime.tryParse('${data['created_at'] ?? ''}');

    double n(String k) => (data[k] as num?)?.toDouble() ?? 0;

    return Scaffold(
      backgroundColor: RemitColors.background,
      appBar: AppBar(
        backgroundColor: RemitColors.background,
        foregroundColor: RemitColors.textPrimary,
        elevation: 0,
        title: const Text('Détail du transfert'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // Bandeau statut
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 28),
              decoration: BoxDecoration(
                color: s.color.withValues(alpha: 0.08),
                borderRadius: RemitStyle.brLg,
              ),
              child: Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: s.color.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(s.icon, color: s.color, size: 32),
                  ),
                  const SizedBox(height: 14),
                  Text(s.label,
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: s.color)),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      RemitStatusUi.description(status),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 13, color: RemitColors.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Bénéficiaire
            _Card(
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: RemitColors.accent.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.person_rounded,
                            color: RemitColors.accent),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name.isEmpty ? 'Bénéficiaire' : name,
                                style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: RemitColors.textPrimary)),
                            Text(phone,
                                style: const TextStyle(
                                    fontSize: 13,
                                    color: RemitColors.textSecondary)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Montants
            _Card(
              child: Column(
                children: [
                  RemitInfoLine('Montant envoyé',
                      '${CurrencyFormatter.format(n('send_amount'))} $sendCur'),
                  RemitInfoLine('Frais',
                      '${CurrencyFormatter.format(n('fee_amount'))} $sendCur'),
                  RemitInfoLine('Taux',
                      '1 $sendCur = ${n('fx_rate').toStringAsFixed(2)} $recvCur'),
                  const Divider(height: 24),
                  RemitInfoLine('Total payé',
                      '${CurrencyFormatter.format(n('total_charged'))} $sendCur',
                      strong: true),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: RemitColors.accentSoft,
                      borderRadius: RemitStyle.br,
                    ),
                    child: Column(
                      children: [
                        const Text('REÇU PAR LE BÉNÉFICIAIRE',
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: RemitColors.textSecondary,
                                letterSpacing: 0.5)),
                        const SizedBox(height: 4),
                        Text(
                          '${CurrencyFormatter.format(n('receive_amount'))} $recvCur',
                          style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: RemitColors.accent),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Infos transaction
            _Card(
              child: Column(
                children: [
                  if (createdAt != null)
                    RemitInfoLine(
                        'Date', DateFormatter.formatDateTime(createdAt)),
                  GestureDetector(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: reference));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Référence copiée'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Référence',
                              style: TextStyle(
                                  fontSize: 13.5,
                                  color: RemitColors.textSecondary)),
                          Row(
                            children: [
                              Text(reference,
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: RemitColors.textPrimary)),
                              const SizedBox(width: 6),
                              const Icon(Icons.copy_rounded,
                                  size: 14, color: RemitColors.textSecondary),
                            ],
                          ),
                        ],
                      ),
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
}

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: RemitColors.surface,
        borderRadius: RemitStyle.br,
        border: Border.all(color: RemitColors.border),
      ),
      child: child,
    );
  }
}
