# Agent Supabase Smoke Test

Ce script valide les flux agent directement contre le projet Supabase distant.

Fichier:
- `tool/agent_supabase_smoke.dart`

Variables requises:
- `AGENT_EMAIL`
- `AGENT_PASSWORD`
- `AGENT_PIN`
- `CLIENT_EMAIL`
- `CLIENT_PASSWORD`
- `CLIENT_PIN`

Variables optionnelles:
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `CASHIN_AMOUNT` par défaut `500`
- `CASHOUT_AMOUNT` par défaut `500`
- `ALLOW_MUTATIONS`

Mode lecture seule:

```bash
AGENT_EMAIL=agent@example.com \
AGENT_PASSWORD='secret' \
AGENT_PIN='1234' \
CLIENT_EMAIL=client@example.com \
CLIENT_PASSWORD='secret' \
CLIENT_PIN='1234' \
dart run tool/agent_supabase_smoke.dart
```

Mode complet avec écritures:

```bash
AGENT_EMAIL=agent@example.com \
AGENT_PASSWORD='secret' \
AGENT_PIN='1234' \
CLIENT_EMAIL=client@example.com \
CLIENT_PASSWORD='secret' \
CLIENT_PIN='1234' \
ALLOW_MUTATIONS=true \
CASHIN_AMOUNT=500 \
CASHOUT_AMOUNT=500 \
dart run tool/agent_supabase_smoke.dart
```

Le mode complet exécute:
1. login agent
2. login client
3. lookup cash-in
4. `agent_cashin`
5. `create_cashout_request`
6. `prepare_cashout_request`
7. `confirm_cashout_request`
8. lecture finale du statut
