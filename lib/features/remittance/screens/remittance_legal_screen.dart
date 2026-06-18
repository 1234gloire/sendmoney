import 'package:flutter/material.dart';

import '../theme/remittance_theme.dart';

/// Documents légaux (CGU, Confidentialité, Mentions légales).
///
/// ⚠️⚠️ CONTENU PROVISOIRE / BROUILLON ⚠️⚠️
/// Les textes ci-dessous ne sont PAS un avis juridique et n'ont aucune valeur
/// légale en l'état. Ils doivent être remplacés par des documents rédigés ou
/// validés par un juriste, adaptés à l'activité de transfert d'argent et aux
/// pays concernés (Sénégal, Congo-Brazzaville), avant toute mise en production.
enum LegalDoc { terms, privacy, legal }

class RemittanceLegalScreen extends StatelessWidget {
  final LegalDoc doc;
  const RemittanceLegalScreen({super.key, required this.doc});

  String get _title => switch (doc) {
        LegalDoc.terms => 'Conditions Générales d\'Utilisation',
        LegalDoc.privacy => 'Politique de confidentialité',
        LegalDoc.legal => 'Mentions légales',
      };

  List<(String, String)> get _sections => switch (doc) {
        LegalDoc.terms => _termsSections,
        LegalDoc.privacy => _privacySections,
        LegalDoc.legal => _legalSections,
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: RemitColors.background,
      appBar: AppBar(
        backgroundColor: RemitColors.background,
        foregroundColor: RemitColors.textPrimary,
        elevation: 0,
        title: Text(_title, style: const TextStyle(fontSize: 16)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // Bandeau brouillon
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: RemitColors.warning.withValues(alpha: 0.12),
                borderRadius: RemitStyle.br,
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline_rounded,
                      color: RemitColors.warning, size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Document provisoire — version finale en cours de '
                      'préparation.',
                      style: TextStyle(
                          fontSize: 12, color: RemitColors.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            for (final s in _sections) ...[
              Text(s.$1,
                  style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: RemitColors.textPrimary)),
              const SizedBox(height: 6),
              Text(s.$2,
                  style: const TextStyle(
                      fontSize: 13.5,
                      height: 1.5,
                      color: RemitColors.textSecondary)),
              const SizedBox(height: 18),
            ],
            const SizedBox(height: 10),
            const Center(
              child: Text('Dernière mise à jour : juin 2026',
                  style:
                      TextStyle(fontSize: 12, color: RemitColors.textHint)),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Contenus PROVISOIRES (à remplacer par du juridique validé) ─────────────────

const _termsSections = <(String, String)>[
  (
    '1. Objet',
    'DiakMoney est un service de transfert d\'argent international permettant '
        'd\'envoyer des fonds entre le Sénégal et le Congo-Brazzaville via les '
        'opérateurs de mobile money partenaires. En utilisant l\'application, '
        'vous acceptez les présentes conditions.',
  ),
  (
    '2. Compte et identité',
    'Vous devez fournir des informations exactes et vérifier votre identité '
        '(KYC) avant d\'effectuer des transferts. Vous êtes responsable de la '
        'confidentialité de votre code PIN et de l\'accès à votre appareil.',
  ),
  (
    '3. Transferts et frais',
    'Les frais et le taux de change applicables sont affichés avant chaque '
        'envoi. Une fois un transfert confirmé, il ne peut généralement pas être '
        'annulé. En cas d\'échec du décaissement, le montant payé vous est '
        'remboursé.',
  ),
  (
    '4. Utilisation conforme',
    'Vous vous engagez à n\'utiliser le service qu\'à des fins licites. Tout '
        'usage frauduleux ou contraire à la réglementation (blanchiment, '
        'financement illégal) entraîne la suspension du compte.',
  ),
  (
    '5. Responsabilité',
    'Le service est fourni « en l\'état ». Nous ne saurions être tenus '
        'responsables des retards ou indisponibilités imputables aux opérateurs '
        'de mobile money ou aux prestataires de paiement.',
  ),
];

const _privacySections = <(String, String)>[
  (
    '1. Données collectées',
    'Nous collectons les informations que vous fournissez (nom, téléphone, '
        'email, pièce d\'identité KYC) ainsi que les données nécessaires au '
        'traitement de vos transferts (montants, bénéficiaires, références).',
  ),
  (
    '2. Utilisation des données',
    'Vos données servent à exécuter vos transferts, vérifier votre identité, '
        'respecter nos obligations légales (lutte anti-blanchiment) et améliorer '
        'le service. Elles ne sont jamais vendues à des tiers.',
  ),
  (
    '3. Partage',
    'Vos données peuvent être partagées avec nos prestataires de paiement '
        '(ex. pawaPay et les opérateurs mobile money) strictement pour exécuter '
        'vos transferts, et avec les autorités lorsque la loi l\'exige.',
  ),
  (
    '4. Sécurité',
    'Vos informations sensibles sont chiffrées. Votre code PIN est stocké de '
        'façon sécurisée et n\'est jamais accessible en clair.',
  ),
  (
    '5. Vos droits',
    'Vous pouvez accéder à vos données, les corriger ou demander la suppression '
        'de votre compte depuis votre profil. Pour toute question, contactez '
        'notre support.',
  ),
];

const _legalSections = <(String, String)>[
  (
    'Éditeur',
    'DiakMoney — [Raison sociale à compléter]. [Adresse à compléter]. '
        '[Numéro d\'immatriculation / RCCM à compléter].',
  ),
  (
    'Contact',
    'Pour toute question : gloirerofie@gmail.com.',
  ),
  (
    'Prestataire de paiement',
    'Les transferts sont exécutés via pawaPay et les opérateurs de mobile money '
        'partenaires dans chaque pays.',
  ),
  (
    'Hébergement des données',
    'Les données sont hébergées sur l\'infrastructure Supabase.',
  ),
];
