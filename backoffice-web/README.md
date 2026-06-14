# SendMoney Backoffice Web

Backoffice web séparé du mobile Flutter, basé sur `React + Tailwind + Supabase`.

## Démarrage

```bash
cd backoffice-web
npm install
npm run dev
```

## Variables d'environnement

Copier `.env.example` vers `.env` puis renseigner :

- `VITE_SUPABASE_URL`
- `VITE_SUPABASE_ANON_KEY`

Le backoffice accepte aussi :

- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`

S'il ne trouve rien, il retombe par défaut sur l'instance Supabase déjà utilisée
par l'app mobile du projet.

## Périmètre initial

- Auth admin/support
- Dashboard
- Utilisateurs
- Transactions
- Agents
- Marchands
- KYC / Documents
- Audit Logs
- Incidents

Le frontend web consomme les mêmes RPC Supabase que le backoffice Flutter existant.

## Décision produit

Le backoffice React est la surface retenue pour les rôles `admin` et `support`.

Conséquence côté mobile Flutter :

- les comptes backoffice ne doivent plus utiliser le backoffice embarqué Flutter ;
- l'app mobile ouvre désormais une surface d'accès vers le backoffice web ;
- les anciennes routes mobiles `/backoffice/...` redirigent désormais vers cette surface web ;
- pour activer l'ouverture directe depuis Flutter, fournir `BACKOFFICE_WEB_URL` via `--dart-define`.

Exemple :

```bash
flutter run --dart-define=BACKOFFICE_WEB_URL=https://votre-backoffice
```
