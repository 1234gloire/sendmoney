# sendmoney

A new Flutter project.

## Getting Started


CAHIER DES CHARGES TECHNIQUE & FONCTIONNEL : WALLET FINTECH CONGO
Version : 1.1 | Statut : Prêt pour Développement | Cible : MVP (Minimum Viable Product)

1. ARCHITECTURE TECHNIQUE DÉTAILLÉE
   Pour garantir la sécurité financière et la montée en charge, l'architecture doit être robuste.

Mobile : Flutter (iOS/Android) avec gestion d'état Riverpod ou Bloc.
Backend : Node.js avec le framework NestJS (TypeScript) pour sa structure modulaire et sa sécurité native.
Base de données : PostgreSQL (Relationnelle pour l'intégrité des transactions).
Cache & Verrous : Redis (Gestion des OTP, sessions et surtout verrous de transaction pour éviter le double débit).
Serveur/Cloud : Dockerisé, déployé sur AWS ou DigitalOcean (Région proche ou CDN pour la latence au Congo).
2. SCHÉMA DE BASE DE DONNÉES (Modèle de Données)
   Voici les tables critiques et leurs relations :

Users : id, phone (indexé), password_hash, pin_hash, role (client, agent, merchant), kyc_status, is_active.
Wallets : id, user_id, balance (Decimal/Numeric pour précision monétaire), currency (XAF), last_transaction_at.
Transactions :
id, reference (unique, ex: TXN-2024-XXXX).
sender_wallet_id, receiver_wallet_id.
amount, fees, net_amount.
type (TRANSFER, DEPOSIT, WITHDRAW, PAYMENT).
status (PENDING, SUCCESS, FAILED, REVERSED).
idempotency_key (pour éviter les doublons).
Agents : id, user_id, location_lat, location_long, shop_name, commission_balance.
OTP_Codes : id, phone, code, expires_at, is_used.
3. SPÉCIFICATIONS FONCTIONNELLES (User Stories)
   A. Le Moteur de Transaction (Le Cœur)
   Règle d'or : Toute transaction doit être Atomique. Si le débit échoue, le crédit ne doit jamais avoir lieu.
   Vérification de solde : Le système doit vérifier balance >= (amount + fees) avant d'initier.
   Idempotence : Chaque requête mobile doit envoyer un UUID unique. Si le serveur reçoit deux fois le même UUID en moins de 30s, il ignore la seconde.
   B. Parcours Agent (Dépôt / Retrait)
   Dépôt (Cash-in) : L'agent saisit le numéro du client -> Le système affiche le nom du client (sécurité) -> L'agent valide -> SMS de confirmation immédiat au client.
   Retrait (Cash-out) :
   Le client génère un Code de Retrait (6 chiffres) sur son app, valable 15 min.
   L'agent saisit ce code sur son interface.
   Le système vérifie la validité et débite le client / crédite l'agent.
   C. Paiement Marchand (QR Code)
   QR Statique : Contient l'ID du marchand. Le client scanne et saisit le montant.
   QR Dynamique : Le marchand saisit 5000 XAF sur son app -> Génère un QR -> Le client scanne -> Le montant est pré-rempli -> Le client valide par PIN.
4. SÉCURITÉ ET COMPLIANCE (Critique)
   Chiffrement : Toutes les communications en HTTPS/TLS 1.3. PIN et mots de passe hashés avec Argon2 ou Bcrypt.
   PIN Transactionnel : Différent du mot de passe de connexion. Requis pour chaque mouvement d'argent.
   Limites (Anti-Fraude) :
   Max par transaction : 500 000 XAF.
   Max par jour : 2 000 000 XAF.
   KYC (Know Your Customer) :
   Upload de la pièce d'identité via l'app.
   Stockage sécurisé des images sur un bucket privé (S3) avec accès restreint.
5. INTERFACE ADMINISTRATEUR (Back-Office Web)
   Développé en React ou Vue.js.

Vue 360° : Voir le solde total circulant dans le système.
Gestion des litiges : Possibilité pour un super-admin de "Reverser" (annuler) une transaction après enquête.
Gestion des Agents : Activer/Désactiver un agent instantanément en cas de fraude suspectée.
Reporting : Exportation des rapports financiers pour la banque centrale (BEAC/COBAC).
6. STRATÉGIE DE DÉPLOIEMENT (Roadmap Technique)
   Phase 1 : Fondations (Mois 1-2)
   Setup Backend + Base de données.
   Module d'authentification + OTP SMS.
   Logique de base du Wallet (Crédit/Débit).
   Phase 2 : Core Business (Mois 3-4)
   Développement des interfaces Mobiles (Client + Agent).
   Moteur de transfert P2P.
   Système de QR Code.
   Phase 3 : Sécurité & Admin (Mois 5)
   Finalisation du Back-office Admin.
   Tests de charge (simuler 10 000 transactions simultanées).
   Audit de sécurité (Pentest).
   Phase 4 : Lancement (Mois 6)
   Bêta test avec 50 utilisateurs et 5 agents.
   Correction des bugs mineurs.
   Lancement officiel.
7. ESTIMATION DES COÛTS OPÉRATIONNELS (Hors dév)
   SMS OTP : Prévoir un budget (ex: Twilio ou agrégateur local comme Infobip).
   Hébergement : Environ 100-200$ / mois au début.
   Maintenance : Prévoir une équipe pour le support technique 24/7.


   glr 
   Après cette passe, le prochain vrai chantier métier sera:

incidents transactionnels
correction / reversal contrôlé par backoffice
traitement des erreurs support
Donc ma reco nette:

maintenant: validation réelle
juste après: gestion des incidents transactionnels
Si tu veux, je te prépare tout de suite le plan de validation réelle exact, compte par compte et action par action.

Le module incidents / disputes / reversal tient maintenant correctement.

La suite logique, si tu veux garder le bon ordre produit, c’est soit:

notifications utilisateur sur l’avancement d’un dossier
soit auth mobile téléphone + OTP pour se rapprocher encore plus de Wave
Mon avis: notifications dossier avant le grand chantier auth.


 Phase 1 client — 2 choses restantes
                                                                                                                                      
  ┌──────────────────┬──────────────────────────────────────────────────────────────────────┐
  │                  │                                                                      │
  ├──────────────────┼──────────────────────────────────────────────────────────────────────┤
  │ ⬜ Profil        │ UI existe, édition non implémentée (modifier nom, téléphone, avatar) │
  ├──────────────────┼──────────────────────────────────────────────────────────────────────┤
  │ ⬜ Notifications │ Rien de commencé                                                     │
  └──────────────────┴──────────────────────────────────────────────────────────────────────┘

  ---
  Phase 2 agent — EN COURS (priorité)

  ┌────────────────────────────────┬──────────────────────────────────────────────────────┐
  │                                │                                                      │
  ├────────────────────────────────┼──────────────────────────────────────────────────────┤
  │ ⬜ Table cashout_requests      │ Supabase — QR temporaire, expirant, usage unique     │
  ├────────────────────────────────┼──────────────────────────────────────────────────────┤
  │ ⬜ RPC process_cashout_request │ Atomique : valide QR + débite client + crédite agent │
  ├────────────────────────────────┼──────────────────────────────────────────────────────┤
  │ ⬜ Écran agent scan QR cashout │ agent_cashout_scan_screen.dart existe mais vide      │
  ├────────────────────────────────┼──────────────────────────────────────────────────────┤
  │ ⬜ Écran agent scan QR cashin  │ agent_cashin_scan_screen.dart existe mais vide       │
  ├────────────────────────────────┼──────────────────────────────────────────────────────┤
  │ ⬜ Espace agent complet        │ Dashboard agent, historique commissions, etc.        │
  └────────────────────────────────┴──────────────────────────────────────────────────────┘

  ---
  Phase 3

  ┌────────────────────────────┬────────────────────────────────────────────┐
  │                            │                                            │
  ├────────────────────────────┼────────────────────────────────────────────┤
  │ ⬜ Espace marchand complet │ Dashboard transactions reçues, stats, etc. │
  ├────────────────────────────┼────────────────────────────────────────────┤
  │ ⬜ Intégration MTN/Airtel  │ Mobile Money (gros chantier)               │
  └────────────────────────────┴────────────────────────────────────────────┘

  ---
  Backoffice — ✅ bugs corrigés, mais UI à vérifier

  Les screens existent tous. À tester fonctionnellement maintenant que les RPCs sont corrigées.

  ---
  Par où tu veux aller ? La Phase 2 agent (scan QR cashout) est la priorité logique car c'est le flux le plus critique encore
  manquant.
