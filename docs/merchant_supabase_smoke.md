# Merchant Supabase Smoke Test

Ce script valide le flux marchand directement contre le projet Supabase distant.

Fichier:
- `tool/merchant_supabase_smoke.dart`

Variables requises:
- `MERCHANT_EMAIL`
- `MERCHANT_PASSWORD`
- `CLIENT_EMAIL`
- `CLIENT_PASSWORD`
- `CLIENT_PIN`

Variables optionnelles:
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `PAYMENT_AMOUNT` par défaut `500`
- `ALLOW_MUTATIONS`

Mode lecture seule:

```bash
MERCHANT_EMAIL=merchant@example.com \
MERCHANT_PASSWORD='secret' \
CLIENT_EMAIL=client@example.com \
CLIENT_PASSWORD='secret' \
CLIENT_PIN='1234' \
dart run tool/merchant_supabase_smoke.dart
```

Mode complet avec écriture:

```bash
MERCHANT_EMAIL=merchant@example.com \
MERCHANT_PASSWORD='secret' \
CLIENT_EMAIL=client@example.com \
CLIENT_PASSWORD='secret' \
CLIENT_PIN='1234' \
ALLOW_MUTATIONS=true \
PAYMENT_AMOUNT=500 \
dart run tool/merchant_supabase_smoke.dart
```

Le mode complet exécute:
1. login marchand
2. login client
3. lecture de la fiche `merchants`
4. vérification négative d'un QR invalide
5. lecture des wallets avant paiement
6. `merchant_payment`
7. lecture des wallets après paiement
8. contrôle des deltas client / marchand
