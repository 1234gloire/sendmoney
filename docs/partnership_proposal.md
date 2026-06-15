# SendMoney — Dossier de partenariat

> **Recherche d'un partenaire établissement de transfert de fonds agréé**
> pour opérer un service de transfert d'argent Sénégal ↔ Congo-Brazzaville.

---

## 1. En une phrase

SendMoney est une application mobile de transfert d'argent **déjà construite et
testée techniquement**, prête à opérer le corridor **Sénégal ↔ Congo-Brazzaville**.
Nous cherchons un **partenaire licencié** (agrément BCEAO / établissement de
transfert de fonds) pour porter la conformité réglementaire, pendant que nous
apportons la technologie, l'expérience utilisateur et la distribution.

---

## 2. Le problème que nous résolvons

Les transferts d'argent entre le Sénégal et le Congo-Brazzaville sont aujourd'hui :
- **chers** (commissions élevées des acteurs traditionnels),
- **lents** ou contraignants (déplacement en agence),
- **peu numériques** (peu d'options mobile-first sur ce corridor précis).

Notre application permet d'envoyer de l'argent **directement de mobile money à
mobile money**, en quelques minutes, depuis le téléphone, avec des frais
transparents.

---

## 3. Ce qui est DÉJÀ construit (notre apport technique)

Contrairement à un projet au stade d'idée, **la technologie existe et fonctionne** :

- **Application mobile complète** (iOS/Android, Flutter) : inscription, KYC,
  parcours d'envoi guidé, carnet de bénéficiaires, historique, profil.
- **Intégration pawaPay opérationnelle** : la collecte mobile money (Orange
  Money, Free Money au Sénégal) a été **testée avec succès en production**.
- **Moteur de transfert robuste** : machine à états atomique, idempotence,
  gestion des échecs et **remboursement automatique**, webhooks signés.
- **Sécurité** : confirmation par biométrie (Face ID / empreinte) + code PIN,
  vérification cryptographique des callbacks (RFC-9421).
- **Conformité applicative** : collecte KYC (identité + pièce), données
  structurées pour le reporting réglementaire.

> En clair : un partenaire n'a pas à investir dans le développement. La brique
> technique est prête à se brancher sur sa licence.

---

## 4. Le corridor ciblé

| | Départ | Arrivée |
|---|---|---|
| **Sens 1** | Sénégal (XOF) — Orange Money, Free Money | Congo-Brazzaville (XAF) — MTN MoMo, Airtel Money |
| **Sens 2** | Congo-Brazzaville (XAF) | Sénégal (XOF) |

Corridor **bidirectionnel**, déjà modélisé dans l'application. Architecture
conçue pour ajouter facilement d'autres corridors par la suite.

---

## 5. Ce que nous recherchons chez le partenaire

- Une **licence / agrément de transfert de fonds** valide (BCEAO pour la zone
  UEMOA, et couverture côté Congo / CEMAC).
- Le **portage de la conformité réglementaire** (AML/CFT, reporting,
  surveillance des transactions).
- L'accès aux **rails de règlement** entre les deux zones.

En contrepartie, nous apportons :
- La **technologie** et son évolution continue.
- L'**expérience utilisateur** et la marque.
- L'**acquisition et l'animation** des utilisateurs.

---

## 6. Modèle économique (à co-définir)

Revenu généré par les **frais de transfert** et la **marge sur le change**,
partagé selon un accord à définir avec le partenaire (commission, revenue share,
ou frais de licence/transaction).

---

## 7. Prochaine étape proposée

Un **échange de 30 minutes** pour :
1. présenter l'application en démonstration,
2. comprendre votre cadre réglementaire et vos rails,
3. évaluer ensemble la faisabilité d'un partenariat.

---

**Contact**
[Nom] — [email] — [téléphone]

*Document de présentation. Les éléments réglementaires (licence, EDD) relèvent du
partenaire ; la conformité applicative et la technologie relèvent de SendMoney.*
