# Goma Cash — Microfinance & crédits

Application de gestion d'une microfinance : **membres et épargne, demandes de crédit, échéancier et suivi des remboursements**.
Groupe 3 — LIC4 LSI & LGL.

| Couche | Technologie |
|---|---|
| App (membres : mobile-first ; agents/admin : web responsive) | Flutter 3.47 |
| Base de données, Auth, Storage, Realtime, tâches planifiées | Supabase (Postgres, RLS, pg_cron, pg_net) |
| Logique serveur | Supabase Edge Functions (Deno / TypeScript) |
| Paiements | MaishaPay (Mobile Money M-Pesa / Airtel Money / Orange Money + cartes Visa/Mastercard) |
| Notifications | Push gratuit sans Firebase (notifications locales + Realtime), WhatsApp (OpenWA auto-hébergé), e-mail (Gmail SMTP) |
| Exports | PDF (`pdf`) et Excel/CSV, téléchargés sur le web ou partagés sur mobile |

## Fonctionnalités

**Membre (mobile)**
- Inscription → validation de l'adhésion par un agent → ouverture automatique des comptes d'épargne **CDF** et **USD**
- Solde, historique des opérations, dépôt via **MaishaPay** (Mobile Money ou carte)
- Simulateur de crédit (mensualités constantes), demande avec pièces justificatives et avaliste
- Suivi : statut de la demande, échéancier, progression, paiement d'une échéance via MaishaPay ou depuis l'épargne
- Notifications en temps réel (in-app + push + WhatsApp + e-mail), préférences par canal, pastilles de compteurs
- Relevé de compte PDF / Excel sur la période de son choix

**Agent / Administrateur (web ou tablette)**
- Tableau de bord : membres, épargne collectée, encours, impayés, activité sur 6 mois
- Membres : validation, suspension, inscription au guichet, dépôts/retraits en espèces, changement de rôle (admin)
- Crédits : mise en analyse, approbation / refus motivé, décaissement (génère l'échéancier), encaissement, prélèvement sur épargne
- Produits de crédit (taux mensuel, plafonds, durée, frais de dossier, épargne requise) — admin
- **Caisse** : ouverture avec fonds initial, entrées/sorties en temps réel, clôture avec comptage et alerte d'écart aux administrateurs, fiche de caisse PDF
- **Statistiques & rapports** : période (7 j, 30 j, 3 mois, 12 mois, personnalisée), flux, taux de remboursement, PAR30, graphiques ; rapport PDF, journal Excel, portefeuille, liste des membres
- Journal des opérations et des paiements MaishaPay, annonces à tous les membres
- Pastilles sur le menu : adhésions à valider, demandes de crédit, crédits à décaisser, notifications non lues

**Automatismes (base de données)**
- Chaque mouvement d'argent passe par une fonction SQL transactionnelle (pas de solde négatif, journal immuable)
- Notifications générées par la base pour **chaque** action (adhésion, dépôt, retrait, demande, analyse, approbation, refus, décaissement, remboursement, échec de paiement…), au membre concerné **et** au personnel quand il doit agir → e-mail et WhatsApp envoyés par l'Edge Function `send-notification`, push affiché par l'app
- Tâche quotidienne (07:00 UTC) : rappel J-3 et jour J, passage en retard, crédit « en souffrance » après 30 jours, expiration des paiements abandonnés

## Structure

```
lib/
  core/        config, thème, formatage, session, routeur, notifications, exports, widgets communs
  data/api.dart   toutes les requêtes Supabase (tables, RPC, Edge Functions, storage)
  models/      modèles + libellés FR
  features/
    auth/      connexion, inscription, mot de passe oublié, attente de validation
    client/    accueil, épargne, crédits, paiement MaishaPay, profil, notifications
    admin/     tableau de bord, caisse, membres, crédits, opérations, statistiques, produits, annonces
supabase/
  migrations/  schéma (init) + v2 (caisse, statistiques, alertes au personnel, badges)
  seed.sql     produits de crédit de démonstration
  functions/   send-notification, maishapay-init, maishapay-check, maishapay-callback, admin-create-member
```

## Mise en route

### 1. Supabase

```powershell
npx supabase login
npx supabase link --project-ref VOTRE_REF
npx supabase db push --remote --include-seed
```

> Mise à jour d'un projet existant : la même commande applique seulement les nouvelles migrations.

Puis, dans l'éditeur SQL du dashboard :

```sql
-- produits de démonstration
-- (coller le contenu de supabase/seed.sql)

-- URL des fonctions + secret partagé pour l'envoi des notifications
insert into private.config (key, value) values
  ('functions_url',  'https://VOTRE_REF.supabase.co/functions/v1'),
  ('webhook_secret', 'la-meme-valeur-que-NOTIFY_WEBHOOK_SECRET');
```

**Premier administrateur** : inscrivez-vous depuis l'app, puis :

```sql
update public.profiles set role = 'admin', status = 'active' where email = 'votre@email.com';
```

### 2. Secrets et Edge Functions

Copiez `supabase/.env.example` en `supabase/.env`, remplissez-le, puis :

```powershell
npx supabase secrets set --env-file supabase/.env
npx supabase functions deploy
```

`supabase/config.toml` désactive la vérification JWT pour `send-notification` (protégée par `x-webhook-secret`)
et `maishapay-callback` (appelée par MaishaPay ; le statut est toujours re-vérifié auprès de l'API).

### 3. Canaux de notification

- **Gmail** : activez la validation en 2 étapes, créez un *mot de passe d'application* → `GMAIL_USER`, `GMAIL_APP_PASSWORD`.
  L'envoi se fait en SMTP SSL sur le port **465** (les ports 25/587 sont bloqués sur Supabase).
  Astuce : configurez aussi ce compte dans *Auth → SMTP Settings* pour les e-mails de confirmation.
- **OpenWA** : créez une session, scannez le QR code, générez une clé API de rôle `OPERATOR` au minimum
  → `OPENWA_URL`, `OPENWA_API_KEY`, `OPENWA_SESSION_ID`. Les numéros sont normalisés en `243XXXXXXXXX@c.us`.
- **Push** : **aucune configuration**. L'app écoute la table `notifications` en temps réel et affiche une notification
  système (Android, iOS, navigateur). Quand l'application Android est fermée, une tâche de fond vérifie les nouvelles
  notifications toutes les 15 minutes (minimum imposé par Android). Les messages urgents arrivent de toute façon
  instantanément par WhatsApp et e-mail. Sur le web (espace admin), autorisez les notifications depuis *Mon profil*.

### 4. MaishaPay

Renseignez `MAISHAPAY_PUBLIC_KEY`, `MAISHAPAY_SECRET_KEY` et `MAISHAPAY_MODE` (`0` sandbox, `1` production).
L'URL de rappel envoyée automatiquement est `https://VOTRE_REF.supabase.co/functions/v1/maishapay-callback`.

Le client MaishaPay est isolé dans `supabase/functions/_shared/maishapay.ts`. La documentation publique de MaishaPay
présente des exemples contradictoires (montant « en centimes » dans le tableau, en unités dans les exemples ;
vérification de statut en GET ou POST). L'implémentation suit les exemples cURL officiels (montant en unités,
`transactionReference` / `publicApiKey` / `secretApiKey` / `order` / `paymentChannel`) : **faites un premier test
en sandbox** et ajustez ce seul fichier si besoin. Le paiement par carte n'est proposé qu'en USD.

### 5. Lancer l'application

Copiez `env.example.json` en `env.json` (URL + clé anon/publishable du projet), puis :

```powershell
flutter run --dart-define-from-file=env.json
```

Espace agent/admin dans le navigateur :

```powershell
flutter run -d chrome --dart-define-from-file=env.json
```

## Sécurité

- RLS sur toutes les tables : un membre ne voit que ses données ; le personnel voit tout.
- Aucune écriture financière directe depuis l'app : uniquement des fonctions SQL `security definer` qui vérifient le rôle.
- Un membre ne peut modifier ni son rôle, ni son statut (trigger de protection).
- `apply_payment` n'est appelable que par le serveur (service role) et est idempotente.
- Les clés MaishaPay, Gmail et OpenWA ne quittent jamais les Edge Functions.
- Opérations en espèces impossibles sans caisse ouverte ; chaque écart de clôture est signalé aux administrateurs.
