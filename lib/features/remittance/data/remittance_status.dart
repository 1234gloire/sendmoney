import 'package:flutter/material.dart';

import '../theme/remittance_theme.dart';

/// Représentation visuelle d'un statut de transfert — partagée entre l'accueil
/// et l'écran de détail.
class RemitStatusUi {
  final String label;
  final IconData icon;
  final Color color;
  const RemitStatusUi(this.label, this.icon, this.color);

  static RemitStatusUi of(String status) {
    switch (status) {
      case 'completed':
        return const RemitStatusUi(
            'Reçu', Icons.check_circle_rounded, RemitColors.success);
      case 'failed':
      case 'cancelled':
        return const RemitStatusUi(
            'Échoué', Icons.cancel_rounded, RemitColors.error);
      case 'expired':
        return const RemitStatusUi(
            'Expiré', Icons.timer_off_rounded, RemitColors.textSecondary);
      case 'refunded':
        return const RemitStatusUi(
            'Remboursé', Icons.replay_rounded, RemitColors.warning);
      case 'refund_pending':
        return const RemitStatusUi('Remboursement en cours',
            Icons.hourglass_top_rounded, RemitColors.warning);
      case 'collecting':
        return const RemitStatusUi(
            'Paiement en attente', Icons.sync_rounded, RemitColors.accent);
      case 'collected':
      case 'disbursing':
        return const RemitStatusUi(
            'Envoi en cours', Icons.sync_rounded, RemitColors.accent);
      default:
        return const RemitStatusUi(
            'En cours', Icons.sync_rounded, RemitColors.accent);
    }
  }

  /// Description longue pour l'écran de détail.
  static String description(String status) {
    switch (status) {
      case 'completed':
        return 'Le bénéficiaire a bien reçu l\'argent.';
      case 'collecting':
        return 'En attente de la validation du paiement sur votre mobile money.';
      case 'collected':
      case 'disbursing':
        return 'Paiement reçu, envoi vers le bénéficiaire en cours.';
      case 'refund_pending':
        return 'Le décaissement a échoué. Votre argent vous est remboursé.';
      case 'refunded':
        return 'Le transfert a échoué et vous avez été remboursé.';
      case 'failed':
      case 'cancelled':
        return 'Ce transfert n\'a pas abouti.';
      case 'expired':
        return 'Le devis a expiré avant le paiement.';
      default:
        return 'Transfert en cours de traitement.';
    }
  }
}
