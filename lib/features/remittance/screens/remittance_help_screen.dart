import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/remittance_theme.dart';

/// Aide & contact : FAQ dépliable + contacts WhatsApp / Email.
///
/// ⚠️ À PERSONNALISER : remplace les coordonnées ci-dessous par les vraies.
const _supportEmail = 'gloirerofie@gmail.com';      // TODO: vrai email support
const _supportWhatsApp = '221773916864';            // TODO: vrai numéro WhatsApp (indicatif inclus, sans +)

class RemittanceHelpScreen extends StatelessWidget {
  const RemittanceHelpScreen({super.key});

  static const _faq = <(String, String)>[
    (
      'Combien de temps prend un transfert ?',
      'En général quelques minutes. Le bénéficiaire reçoit l\'argent sur son '
          'compte mobile money dès que le paiement est confirmé.',
    ),
    (
      'Quels sont les frais ?',
      'Les frais sont affichés clairement avant chaque envoi, à l\'étape du '
          'montant. Aucun frais caché : ce que vous voyez est ce que vous payez.',
    ),
    (
      'Que se passe-t-il si le transfert échoue ?',
      'Si le bénéficiaire ne peut pas être crédité, vous êtes automatiquement '
          'remboursé du montant total payé. Vous pouvez suivre l\'état dans '
          'l\'historique de vos transferts.',
    ),
    (
      'Quels pays et opérateurs sont disponibles ?',
      'Sénégal (Orange Money, Free Money) et Congo-Brazzaville (MTN MoMo, '
          'Airtel Money), dans les deux sens.',
    ),
    (
      'Pourquoi dois-je vérifier mon identité (KYC) ?',
      'La vérification d\'identité est obligatoire pour les transferts d\'argent '
          'internationaux (réglementation anti-blanchiment). Elle protège votre '
          'compte et garantit la sécurité des transactions.',
    ),
    (
      'Comment confirmer un envoi ?',
      'Avec votre code PIN ou votre biométrie (Face ID / empreinte). Vous pouvez '
          'choisir votre méthode dans Profil → Méthode de confirmation.',
    ),
  ];

  Future<void> _openWhatsApp() async {
    final uri = Uri.parse(
      'https://wa.me/$_supportWhatsApp?text=${Uri.encodeComponent('Bonjour, j\'ai besoin d\'aide avec DiakMoney.')}',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openEmail() async {
    final uri = Uri(
      scheme: 'mailto',
      path: _supportEmail,
      query: 'subject=${Uri.encodeComponent('Support DiakMoney')}',
    );
    await launchUrl(uri);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: RemitColors.background,
      appBar: AppBar(
        backgroundColor: RemitColors.background,
        foregroundColor: RemitColors.textPrimary,
        elevation: 0,
        title: const Text('Aide & contact'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // Bloc contact
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [RemitColors.gradientStart, RemitColors.gradientEnd],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: RemitStyle.brLg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Besoin d\'aide ?',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  const Text(
                    'Notre équipe est là pour vous. Réponse rapide via WhatsApp.',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _ContactButton(
                          icon: Icons.chat_rounded,
                          label: 'WhatsApp',
                          onTap: _openWhatsApp,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _ContactButton(
                          icon: Icons.email_rounded,
                          label: 'Email',
                          onTap: _openEmail,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const Text('Questions fréquentes',
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: RemitColors.textPrimary)),
            const SizedBox(height: 12),
            ..._faq.map((qa) => _FaqItem(question: qa.$1, answer: qa.$2)),
          ],
        ),
      ),
    );
  }
}

class _ContactButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ContactButton(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: RemitStyle.br,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: RemitColors.accent, size: 20),
            const SizedBox(width: 8),
            Text(label,
                style: const TextStyle(
                    color: RemitColors.accent,
                    fontWeight: FontWeight.w700,
                    fontSize: 14)),
          ],
        ),
      ),
    );
  }
}

class _FaqItem extends StatefulWidget {
  final String question;
  final String answer;
  const _FaqItem({required this.question, required this.answer});

  @override
  State<_FaqItem> createState() => _FaqItemState();
}

class _FaqItemState extends State<_FaqItem> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: RemitColors.surface,
        borderRadius: RemitStyle.br,
        border: Border.all(color: RemitColors.border),
      ),
      child: Theme(
        // Retire les lignes de séparation par défaut de l'ExpansionTile
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          shape: const Border(),
          collapsedShape: const Border(),
          iconColor: RemitColors.accent,
          collapsedIconColor: RemitColors.textSecondary,
          onExpansionChanged: (v) => setState(() => _open = v),
          title: Text(
            widget.question,
            style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: _open ? RemitColors.accent : RemitColors.textPrimary),
          ),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                widget.answer,
                style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: RemitColors.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
