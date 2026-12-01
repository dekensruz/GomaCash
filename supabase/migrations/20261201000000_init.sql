-- =====================================================================
-- Goma Cash — Microfinance : schéma initial
-- Membres, épargne, crédits, échéancier, remboursements, paiements
-- MaishaPay, notifications (push / e-mail / WhatsApp).
-- =====================================================================

create extension if not exists pgcrypto;
create extension if not exists pg_net;
create extension if not exists pg_cron;

create schema if not exists private;

-- ---------------------------------------------------------------------
-- Configuration privée (non exposée par l'API)
--   functions_url  : https://<ref>.supabase.co/functions/v1
--   webhook_secret : même valeur que le secret NOTIFY_WEBHOOK_SECRET
-- ---------------------------------------------------------------------
create table if not exists private.config (
  key   text primary key,
  value text not null
);

-- ---------------------------------------------------------------------
-- Types
-- ---------------------------------------------------------------------
create type public.user_role      as enum ('member', 'agent', 'admin');
create type public.member_status  as enum ('pending', 'active', 'suspended');
create type public.currency_code  as enum ('CDF', 'USD');
create type public.tx_type        as enum ('deposit', 'withdrawal', 'loan_disbursement', 'loan_repayment', 'fee', 'interest');
create type public.pay_method     as enum ('cash', 'mobile_money', 'card', 'savings');
create type public.loan_status    as enum ('pending', 'under_review', 'approved', 'rejected', 'active', 'completed', 'defaulted', 'cancelled');
create type public.inst_status    as enum ('pending', 'partial', 'paid', 'overdue');
create type public.payment_status as enum ('pending', 'processing', 'success', 'failed', 'cancelled', 'expired');
create type public.payment_purpose as enum ('deposit', 'loan_repayment');

create sequence if not exists public.member_number_seq start 1000;
create sequence if not exists public.account_number_seq start 100000;
create sequence if not exists public.loan_number_seq start 5000;

-- ---------------------------------------------------------------------
-- Profils
-- ---------------------------------------------------------------------
create table public.profiles (
  id               uuid primary key references auth.users(id) on delete cascade,
  member_number    text unique not null default ('GC-' || nextval('public.member_number_seq')),
  full_name        text not null default '',
  email            text,
  phone            text,
  address          text,
  occupation       text,
  birth_date       date,
  id_number        text,
  avatar_url       text,
  id_document_path text,
  role             public.user_role not null default 'member',
  status           public.member_status not null default 'pending',
  notify_push      boolean not null default true,
  notify_email     boolean not null default true,
  notify_whatsapp  boolean not null default true,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);

create index on public.profiles (role);
create index on public.profiles (status);

-- ---------------------------------------------------------------------
-- Comptes d'épargne
-- ---------------------------------------------------------------------
create table public.savings_accounts (
  id             uuid primary key default gen_random_uuid(),
  member_id      uuid not null references public.profiles(id) on delete cascade,
  account_number text unique not null,
  currency       public.currency_code not null,
  balance        numeric(14,2) not null default 0 check (balance >= 0),
  is_active      boolean not null default true,
  created_at     timestamptz not null default now(),
  unique (member_id, currency)
);

-- ---------------------------------------------------------------------
-- Produits de crédit
-- ---------------------------------------------------------------------
create table public.loan_products (
  id                  uuid primary key default gen_random_uuid(),
  name                text not null,
  description         text,
  currency            public.currency_code not null default 'USD',
  monthly_rate        numeric(6,3) not null check (monthly_rate >= 0),   -- % par mois
  min_amount          numeric(14,2) not null default 0,
  max_amount          numeric(14,2) not null,
  min_months          int not null default 1,
  max_months          int not null default 12,
  fee_percent         numeric(5,2) not null default 0,                    -- frais de dossier %
  min_savings_percent numeric(5,2) not null default 0,                    -- épargne requise (% du montant)
  is_active           boolean not null default true,
  created_at          timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- Crédits (demande -> décaissement -> remboursement)
-- ---------------------------------------------------------------------
create table public.loans (
  id               uuid primary key default gen_random_uuid(),
  loan_number      text unique not null default ('CR-' || nextval('public.loan_number_seq')),
  member_id        uuid not null references public.profiles(id) on delete cascade,
  product_id       uuid not null references public.loan_products(id),
  currency         public.currency_code not null,
  amount           numeric(14,2) not null check (amount > 0),
  duration_months  int not null check (duration_months > 0),
  monthly_rate     numeric(6,3) not null,
  purpose          text not null,
  monthly_income   numeric(14,2),
  guarantor_name   text,
  guarantor_phone  text,
  status           public.loan_status not null default 'pending',
  installment      numeric(14,2),
  total_interest   numeric(14,2),
  total_due        numeric(14,2),
  amount_paid      numeric(14,2) not null default 0,
  fee_amount       numeric(14,2) not null default 0,
  review_note      text,
  reviewed_by      uuid references public.profiles(id),
  reviewed_at      timestamptz,
  disbursed_at     timestamptz,
  disbursed_by     uuid references public.profiles(id),
  first_due_date   date,
  completed_at     timestamptz,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);
create index on public.loans (member_id);
create index on public.loans (status);

create table public.loan_documents (
  id          uuid primary key default gen_random_uuid(),
  loan_id     uuid not null references public.loans(id) on delete cascade,
  name        text not null,
  path        text not null,
  uploaded_by uuid references public.profiles(id),
  created_at  timestamptz not null default now()
);

create table public.loan_installments (
  id           uuid primary key default gen_random_uuid(),
  loan_id      uuid not null references public.loans(id) on delete cascade,
  number       int not null,
  due_date     date not null,
  principal    numeric(14,2) not null,
  interest     numeric(14,2) not null,
  amount_due   numeric(14,2) not null,
  amount_paid  numeric(14,2) not null default 0,
  status       public.inst_status not null default 'pending',
  paid_at      timestamptz,
  unique (loan_id, number)
);
create index on public.loan_installments (due_date) where status <> 'paid';

-- ---------------------------------------------------------------------
-- Paiements MaishaPay
-- ---------------------------------------------------------------------
create table public.payments (
  id              uuid primary key default gen_random_uuid(),
  reference       text unique not null default ('GCP-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,16))),
  member_id       uuid not null references public.profiles(id) on delete cascade,
  purpose         public.payment_purpose not null,
  account_id      uuid references public.savings_accounts(id),
  loan_id         uuid references public.loans(id),
  amount          numeric(14,2) not null check (amount > 0),
  currency        public.currency_code not null,
  channel         text not null check (channel in ('MOBILEMONEY', 'CARD')),
  provider        text not null,
  phone           text,
  status          public.payment_status not null default 'pending',
  provider_tx_id  text,
  payment_page    text,
  provider_response jsonb,
  applied_at      timestamptz,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);
create index on public.payments (member_id);
create index on public.payments (status);

-- ---------------------------------------------------------------------
-- Transactions (journal immuable des mouvements d'épargne et de crédit)
-- ---------------------------------------------------------------------
create table public.transactions (
  id            uuid primary key default gen_random_uuid(),
  member_id     uuid not null references public.profiles(id) on delete cascade,
  account_id    uuid references public.savings_accounts(id),
  loan_id       uuid references public.loans(id),
  payment_id    uuid references public.payments(id),
  type          public.tx_type not null,
  method        public.pay_method not null default 'cash',
  currency      public.currency_code not null,
  amount        numeric(14,2) not null check (amount > 0),
  balance_after numeric(14,2),
  description   text,
  reference     text unique not null default ('TX-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,12))),
  performed_by  uuid references public.profiles(id),
  created_at    timestamptz not null default now()
);
create index on public.transactions (member_id, created_at desc);
create index on public.transactions (account_id, created_at desc);
create index on public.transactions (loan_id);

-- ---------------------------------------------------------------------
-- Notifications
-- ---------------------------------------------------------------------
create table public.notifications (
  id              uuid primary key default gen_random_uuid(),
  user_id         uuid not null references public.profiles(id) on delete cascade,
  title           text not null,
  body            text not null,
  type            text not null default 'info',
  data            jsonb not null default '{}'::jsonb,
  channels        text[] not null default array['push','email','whatsapp'],
  read_at         timestamptz,
  push_status     text,
  email_status    text,
  whatsapp_status text,
  created_at      timestamptz not null default now()
);
create index on public.notifications (user_id, created_at desc);

create table public.device_tokens (
  token      text primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  platform   text,
  updated_at timestamptz not null default now()
);

-- =====================================================================
-- Fonctions utilitaires
-- =====================================================================
create or replace function public.current_role_name()
returns public.user_role language sql stable security definer set search_path = public as $$
  select role from public.profiles where id = auth.uid()
$$;

create or replace function public.is_staff()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select role in ('agent','admin') from public.profiles where id = auth.uid()), false)
$$;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select role = 'admin' from public.profiles where id = auth.uid()), false)
$$;

create or replace function private.assert_staff()
returns void language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_staff() then
    raise exception 'Accès réservé au personnel' using errcode = '42501';
  end if;
end $$;

create or replace function private.touch_updated_at()
returns trigger language plpgsql as $$
begin new.updated_at := now(); return new; end $$;

create trigger trg_profiles_touch before update on public.profiles for each row execute function private.touch_updated_at();
create trigger trg_loans_touch    before update on public.loans    for each row execute function private.touch_updated_at();
create trigger trg_payments_touch before update on public.payments for each row execute function private.touch_updated_at();

create or replace function public.fmt_money(p_amount numeric, p_currency public.currency_code)
returns text language sql stable as $$
  select case when p_currency = 'USD'
    then '$' || to_char(p_amount, 'FM999G999G990D00')
    else to_char(p_amount, 'FM999G999G990') || ' FC' end
$$;

-- Envoi d'une notification (insertion -> trigger -> Edge Function)
create or replace function private.notify(
  p_user uuid, p_title text, p_body text, p_type text default 'info',
  p_data jsonb default '{}'::jsonb, p_channels text[] default array['push','email','whatsapp'])
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  insert into public.notifications (user_id, title, body, type, data, channels)
  values (p_user, p_title, p_body, p_type, p_data, p_channels)
  returning id into v_id;
  return v_id;
end $$;

-- =====================================================================
-- Création automatique du profil à l'inscription
-- =====================================================================
create or replace function private.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email, full_name, phone)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data->>'full_name', ''),
    coalesce(new.raw_user_meta_data->>'phone', new.phone)
  )
  on conflict (id) do nothing;
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function private.handle_new_user();

-- Un membre ne peut pas modifier son rôle, son statut ni son numéro
create or replace function private.protect_profile_fields()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_staff() then
    new.role := old.role;
    new.status := old.status;
    new.member_number := old.member_number;
    new.email := old.email;
  end if;
  if auth.uid() is not null and not public.is_admin() then
    new.role := old.role;
  end if;
  return new;
end $$;

create trigger trg_profiles_protect before update on public.profiles
  for each row execute function private.protect_profile_fields();

-- =====================================================================
-- Membres : activation (création des comptes CDF et USD)
-- =====================================================================
create or replace function public.activate_member(p_member uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_name text;
begin
  perform private.assert_staff();
  update public.profiles set status = 'active' where id = p_member returning full_name into v_name;
  if not found then raise exception 'Membre introuvable'; end if;

  insert into public.savings_accounts (member_id, account_number, currency)
  values (p_member, 'EP-CDF-' || nextval('public.account_number_seq'), 'CDF')
  on conflict (member_id, currency) do nothing;
  insert into public.savings_accounts (member_id, account_number, currency)
  values (p_member, 'EP-USD-' || nextval('public.account_number_seq'), 'USD')
  on conflict (member_id, currency) do nothing;

  perform private.notify(p_member, 'Bienvenue chez Goma Cash 🎉',
    'Bonjour ' || coalesce(nullif(v_name,''), 'cher membre') ||
    ', votre adhésion est validée. Vos comptes d''épargne CDF et USD sont ouverts.', 'account');
end $$;

create or replace function public.set_member_status(p_member uuid, p_status public.member_status)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_staff();
  if p_status = 'active' then
    perform public.activate_member(p_member);
  else
    update public.profiles set status = p_status where id = p_member;
    if p_status = 'suspended' then
      perform private.notify(p_member, 'Compte suspendu',
        'Votre compte Goma Cash a été suspendu. Contactez votre agence pour plus d''informations.', 'account');
    end if;
  end if;
end $$;

create or replace function public.set_member_role(p_member uuid, p_role public.user_role)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Réservé aux administrateurs' using errcode = '42501'; end if;
  update public.profiles set role = p_role, status = 'active' where id = p_member;
end $$;

-- =====================================================================
-- Épargne : dépôt / retrait (mouvement atomique + journal)
-- =====================================================================
create or replace function private.post_account_movement(
  p_account uuid, p_type public.tx_type, p_amount numeric, p_method public.pay_method,
  p_description text, p_payment uuid default null, p_loan uuid default null, p_by uuid default null)
returns public.transactions language plpgsql security definer set search_path = public as $$
declare
  v_acc public.savings_accounts;
  v_sign int;
  v_tx public.transactions;
begin
  if p_amount is null or p_amount <= 0 then raise exception 'Montant invalide'; end if;
  select * into v_acc from public.savings_accounts where id = p_account for update;
  if not found then raise exception 'Compte introuvable'; end if;
  if not v_acc.is_active then raise exception 'Compte inactif'; end if;

  v_sign := case when p_type in ('deposit','loan_disbursement','interest') then 1 else -1 end;
  if v_sign < 0 and v_acc.balance < p_amount then
    raise exception 'Solde insuffisant (disponible : %)', public.fmt_money(v_acc.balance, v_acc.currency);
  end if;

  update public.savings_accounts set balance = balance + v_sign * p_amount
  where id = p_account returning * into v_acc;

  insert into public.transactions (member_id, account_id, loan_id, payment_id, type, method, currency, amount, balance_after, description, performed_by)
  values (v_acc.member_id, p_account, p_loan, p_payment, p_type, p_method, v_acc.currency, p_amount, v_acc.balance, p_description, p_by)
  returning * into v_tx;
  return v_tx;
end $$;

create or replace function public.staff_deposit(p_account uuid, p_amount numeric, p_description text default null)
returns public.transactions language plpgsql security definer set search_path = public as $$
declare v_tx public.transactions;
begin
  perform private.assert_staff();
  v_tx := private.post_account_movement(p_account, 'deposit', p_amount, 'cash', coalesce(p_description, 'Dépôt au guichet'), null, null, auth.uid());
  perform private.notify(v_tx.member_id, 'Dépôt reçu',
    'Votre dépôt de ' || public.fmt_money(v_tx.amount, v_tx.currency) || ' a été crédité. Nouveau solde : ' ||
    public.fmt_money(v_tx.balance_after, v_tx.currency) || '. Réf. ' || v_tx.reference, 'transaction',
    jsonb_build_object('transaction_id', v_tx.id));
  return v_tx;
end $$;

create or replace function public.staff_withdraw(p_account uuid, p_amount numeric, p_description text default null)
returns public.transactions language plpgsql security definer set search_path = public as $$
declare v_tx public.transactions;
begin
  perform private.assert_staff();
  v_tx := private.post_account_movement(p_account, 'withdrawal', p_amount, 'cash', coalesce(p_description, 'Retrait au guichet'), null, null, auth.uid());
  perform private.notify(v_tx.member_id, 'Retrait effectué',
    'Un retrait de ' || public.fmt_money(v_tx.amount, v_tx.currency) || ' a été effectué sur votre compte. Nouveau solde : ' ||
    public.fmt_money(v_tx.balance_after, v_tx.currency) || '. Réf. ' || v_tx.reference, 'transaction',
    jsonb_build_object('transaction_id', v_tx.id));
  return v_tx;
end $$;

-- =====================================================================
-- Crédits : calcul d'échéancier (annuités constantes)
-- =====================================================================
create or replace function public.loan_installment_amount(p_amount numeric, p_rate numeric, p_months int)
returns numeric language sql immutable as $$
  select case when p_rate = 0 then round(p_amount / p_months, 2)
    else round(p_amount * (p_rate/100) / (1 - power(1 + p_rate/100, -p_months)), 2) end
$$;

-- Demande de crédit par le membre
create or replace function public.request_loan(
  p_product uuid, p_amount numeric, p_months int, p_purpose text,
  p_monthly_income numeric default null, p_guarantor_name text default null, p_guarantor_phone text default null)
returns public.loans language plpgsql security definer set search_path = public as $$
declare
  v_prod public.loan_products;
  v_prof public.profiles;
  v_loan public.loans;
  v_inst numeric;
  v_open int;
  v_savings numeric;
begin
  select * into v_prof from public.profiles where id = auth.uid();
  if v_prof.status <> 'active' then raise exception 'Votre adhésion doit être validée avant de demander un crédit'; end if;

  select * into v_prod from public.loan_products where id = p_product and is_active;
  if not found then raise exception 'Produit de crédit indisponible'; end if;
  if p_amount < v_prod.min_amount or p_amount > v_prod.max_amount then
    raise exception 'Le montant doit être compris entre % et %',
      public.fmt_money(v_prod.min_amount, v_prod.currency), public.fmt_money(v_prod.max_amount, v_prod.currency);
  end if;
  if p_months < v_prod.min_months or p_months > v_prod.max_months then
    raise exception 'La durée doit être comprise entre % et % mois', v_prod.min_months, v_prod.max_months;
  end if;

  select count(*) into v_open from public.loans
  where member_id = auth.uid() and status in ('pending','under_review','approved','active');
  if v_open > 0 then raise exception 'Vous avez déjà un crédit en cours ou une demande en attente'; end if;

  if v_prod.min_savings_percent > 0 then
    select coalesce(balance,0) into v_savings from public.savings_accounts
    where member_id = auth.uid() and currency = v_prod.currency;
    if coalesce(v_savings,0) < p_amount * v_prod.min_savings_percent / 100 then
      raise exception 'Épargne insuffisante : % requis sur votre compte %',
        public.fmt_money(p_amount * v_prod.min_savings_percent / 100, v_prod.currency), v_prod.currency;
    end if;
  end if;

  v_inst := public.loan_installment_amount(p_amount, v_prod.monthly_rate, p_months);

  insert into public.loans (member_id, product_id, currency, amount, duration_months, monthly_rate, purpose,
    monthly_income, guarantor_name, guarantor_phone, installment, total_due, total_interest, fee_amount)
  values (auth.uid(), p_product, v_prod.currency, p_amount, p_months, v_prod.monthly_rate, p_purpose,
    p_monthly_income, p_guarantor_name, p_guarantor_phone, v_inst, v_inst * p_months, v_inst * p_months - p_amount,
    round(p_amount * v_prod.fee_percent / 100, 2))
  returning * into v_loan;

  perform private.notify(auth.uid(), 'Demande de crédit reçue',
    'Votre demande ' || v_loan.loan_number || ' de ' || public.fmt_money(p_amount, v_prod.currency) ||
    ' est en cours de traitement. Nous vous informerons de la décision.', 'loan',
    jsonb_build_object('loan_id', v_loan.id));
  return v_loan;
end $$;

create or replace function public.cancel_loan_request(p_loan uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.loans set status = 'cancelled'
  where id = p_loan and member_id = auth.uid() and status in ('pending','under_review');
  if not found then raise exception 'Cette demande ne peut plus être annulée'; end if;
end $$;

-- Décision du comité de crédit
create or replace function public.review_loan(p_loan uuid, p_decision public.loan_status, p_note text default null)
returns public.loans language plpgsql security definer set search_path = public as $$
declare v_loan public.loans;
begin
  perform private.assert_staff();
  if p_decision not in ('under_review','approved','rejected') then raise exception 'Décision invalide'; end if;

  update public.loans set status = p_decision, review_note = p_note, reviewed_by = auth.uid(), reviewed_at = now()
  where id = p_loan and status in ('pending','under_review')
  returning * into v_loan;
  if not found then raise exception 'Demande introuvable ou déjà traitée'; end if;

  if p_decision = 'approved' then
    perform private.notify(v_loan.member_id, 'Crédit approuvé ✅',
      'Bonne nouvelle ! Votre crédit ' || v_loan.loan_number || ' de ' || public.fmt_money(v_loan.amount, v_loan.currency) ||
      ' est approuvé. Le décaissement sera effectué sous peu.', 'loan', jsonb_build_object('loan_id', v_loan.id));
  elsif p_decision = 'rejected' then
    perform private.notify(v_loan.member_id, 'Demande de crédit refusée',
      'Votre demande ' || v_loan.loan_number || ' n''a pas été retenue.' ||
      coalesce(' Motif : ' || p_note, ''), 'loan', jsonb_build_object('loan_id', v_loan.id));
  else
    perform private.notify(v_loan.member_id, 'Demande en analyse',
      'Votre demande ' || v_loan.loan_number || ' est en cours d''analyse par notre comité de crédit.', 'loan',
      jsonb_build_object('loan_id', v_loan.id), array['push']);
  end if;
  return v_loan;
end $$;

-- Décaissement : crédite le compte d'épargne + génère l'échéancier
create or replace function public.disburse_loan(p_loan uuid, p_first_due date default null)
returns public.loans language plpgsql security definer set search_path = public as $$
declare
  v_loan public.loans;
  v_acc uuid;
  v_first date;
  v_balance numeric;
  v_rate numeric;
  v_interest numeric;
  v_principal numeric;
  v_due numeric;
  i int;
begin
  perform private.assert_staff();
  select * into v_loan from public.loans where id = p_loan for update;
  if not found or v_loan.status <> 'approved' then raise exception 'Le crédit doit être approuvé avant décaissement'; end if;

  select id into v_acc from public.savings_accounts where member_id = v_loan.member_id and currency = v_loan.currency;
  if v_acc is null then raise exception 'Le membre n''a pas de compte en %', v_loan.currency; end if;

  v_first := coalesce(p_first_due, (current_date + interval '1 month')::date);
  v_rate := v_loan.monthly_rate / 100;
  v_balance := v_loan.amount;

  delete from public.loan_installments where loan_id = p_loan;
  for i in 1..v_loan.duration_months loop
    v_interest := round(v_balance * v_rate, 2);
    if i = v_loan.duration_months then
      v_principal := v_balance;
    else
      v_principal := v_loan.installment - v_interest;
    end if;
    v_due := v_principal + v_interest;
    insert into public.loan_installments (loan_id, number, due_date, principal, interest, amount_due)
    values (p_loan, i, (v_first + ((i-1) || ' months')::interval)::date, v_principal, v_interest, v_due);
    v_balance := v_balance - v_principal;
  end loop;

  update public.loans set
    status = 'active', disbursed_at = now(), disbursed_by = auth.uid(), first_due_date = v_first,
    total_due = (select sum(amount_due) from public.loan_installments where loan_id = p_loan),
    total_interest = (select sum(interest) from public.loan_installments where loan_id = p_loan)
  where id = p_loan returning * into v_loan;

  perform private.post_account_movement(v_acc, 'loan_disbursement', v_loan.amount, 'cash',
    'Décaissement crédit ' || v_loan.loan_number, null, p_loan, auth.uid());
  if v_loan.fee_amount > 0 then
    perform private.post_account_movement(v_acc, 'fee', v_loan.fee_amount, 'savings',
      'Frais de dossier ' || v_loan.loan_number, null, p_loan, auth.uid());
  end if;

  perform private.notify(v_loan.member_id, 'Crédit décaissé 💰',
    public.fmt_money(v_loan.amount, v_loan.currency) || ' ont été versés sur votre compte d''épargne ' || v_loan.currency ||
    '. Première échéance de ' || public.fmt_money(v_loan.installment, v_loan.currency) || ' le ' ||
    to_char(v_first, 'DD/MM/YYYY') || '.', 'loan', jsonb_build_object('loan_id', v_loan.id));
  return v_loan;
end $$;

-- Imputation d'un remboursement sur les échéances (les plus anciennes d'abord)
create or replace function private.apply_loan_repayment(
  p_loan uuid, p_amount numeric, p_method public.pay_method, p_payment uuid default null, p_by uuid default null)
returns public.loans language plpgsql security definer set search_path = public as $$
declare
  v_loan public.loans;
  v_left numeric := p_amount;
  v_inst record;
  v_part numeric;
  v_remaining numeric;
begin
  select * into v_loan from public.loans where id = p_loan for update;
  if not found or v_loan.status not in ('active','defaulted') then raise exception 'Ce crédit n''est pas en cours de remboursement'; end if;
  v_remaining := v_loan.total_due - v_loan.amount_paid;
  if p_amount <= 0 then raise exception 'Montant invalide'; end if;
  if p_amount > v_remaining + 0.009 then
    raise exception 'Le montant dépasse le reste à payer (%)', public.fmt_money(v_remaining, v_loan.currency);
  end if;

  for v_inst in select * from public.loan_installments where loan_id = p_loan and status <> 'paid' order by number loop
    exit when v_left <= 0;
    v_part := least(v_left, v_inst.amount_due - v_inst.amount_paid);
    update public.loan_installments set
      amount_paid = amount_paid + v_part,
      status = case when amount_paid + v_part >= amount_due then 'paid'::public.inst_status
                    when due_date < current_date then 'overdue'::public.inst_status
                    else 'partial'::public.inst_status end,
      paid_at = case when amount_paid + v_part >= amount_due then now() else paid_at end
    where id = v_inst.id;
    v_left := v_left - v_part;
  end loop;

  update public.loans set amount_paid = amount_paid + p_amount,
    -- retards régularisés : le crédit redevient sain
    status = case when status = 'defaulted' and not exists (
        select 1 from public.loan_installments where loan_id = p_loan and status = 'overdue')
      then 'active'::public.loan_status else status end
  where id = p_loan returning * into v_loan;

  if p_method <> 'savings' then
    insert into public.transactions (member_id, loan_id, payment_id, type, method, currency, amount, description, performed_by)
    values (v_loan.member_id, p_loan, p_payment, 'loan_repayment', p_method, v_loan.currency, p_amount,
      'Remboursement crédit ' || v_loan.loan_number, p_by);
  end if;

  if not exists (select 1 from public.loan_installments where loan_id = p_loan and status <> 'paid') then
    update public.loans set status = 'completed', completed_at = now() where id = p_loan returning * into v_loan;
    perform private.notify(v_loan.member_id, 'Crédit soldé 🎉',
      'Félicitations ! Votre crédit ' || v_loan.loan_number || ' est entièrement remboursé.', 'loan',
      jsonb_build_object('loan_id', v_loan.id));
  else
    perform private.notify(v_loan.member_id, 'Remboursement reçu',
      'Nous avons reçu ' || public.fmt_money(p_amount, v_loan.currency) || ' pour le crédit ' || v_loan.loan_number ||
      '. Reste à payer : ' || public.fmt_money(v_loan.total_due - v_loan.amount_paid, v_loan.currency) || '.', 'loan',
      jsonb_build_object('loan_id', v_loan.id));
  end if;
  return v_loan;
end $$;

-- Remboursement au guichet (espèces)
create or replace function public.staff_repay_loan(p_loan uuid, p_amount numeric)
returns public.loans language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_staff();
  return private.apply_loan_repayment(p_loan, p_amount, 'cash', null, auth.uid());
end $$;

-- Remboursement depuis l'épargne (par le membre ou le personnel)
create or replace function public.repay_from_savings(p_loan uuid, p_amount numeric)
returns public.loans language plpgsql security definer set search_path = public as $$
declare v_loan public.loans; v_acc uuid;
begin
  select * into v_loan from public.loans where id = p_loan;
  if not found then raise exception 'Crédit introuvable'; end if;
  if v_loan.member_id <> auth.uid() and not public.is_staff() then raise exception 'Accès refusé' using errcode = '42501'; end if;
  select id into v_acc from public.savings_accounts where member_id = v_loan.member_id and currency = v_loan.currency;
  perform private.post_account_movement(v_acc, 'loan_repayment', p_amount, 'savings',
    'Remboursement crédit ' || v_loan.loan_number || ' depuis l''épargne', null, p_loan, auth.uid());
  return private.apply_loan_repayment(p_loan, p_amount, 'savings', null, auth.uid());
end $$;

-- =====================================================================
-- Paiements MaishaPay : application idempotente (appelée par les Edge Functions)
-- =====================================================================
create or replace function public.apply_payment(p_payment uuid)
returns public.payments language plpgsql security definer set search_path = public as $$
declare v_pay public.payments;
begin
  select * into v_pay from public.payments where id = p_payment for update;
  if not found then raise exception 'Paiement introuvable'; end if;
  if v_pay.applied_at is not null then return v_pay; end if;

  if v_pay.purpose = 'deposit' then
    perform private.post_account_movement(v_pay.account_id, 'deposit', v_pay.amount,
      case when v_pay.channel = 'CARD' then 'card'::public.pay_method else 'mobile_money'::public.pay_method end,
      'Dépôt ' || v_pay.provider || ' via MaishaPay', v_pay.id, null, null);
    perform private.notify(v_pay.member_id, 'Dépôt confirmé',
      'Votre dépôt de ' || public.fmt_money(v_pay.amount, v_pay.currency) || ' via ' || v_pay.provider ||
      ' a été crédité sur votre compte. Réf. ' || v_pay.reference, 'transaction', jsonb_build_object('payment_id', v_pay.id));
  else
    perform private.apply_loan_repayment(v_pay.loan_id, v_pay.amount,
      case when v_pay.channel = 'CARD' then 'card'::public.pay_method else 'mobile_money'::public.pay_method end,
      v_pay.id, null);
  end if;

  update public.payments set status = 'success', applied_at = now() where id = p_payment returning * into v_pay;
  return v_pay;
end $$;
revoke execute on function public.apply_payment(uuid) from public, anon, authenticated;

-- =====================================================================
-- Diffusion de messages par le personnel
-- =====================================================================
create or replace function public.broadcast_notification(
  p_title text, p_body text, p_channels text[] default array['push','email','whatsapp'], p_only_active boolean default true)
returns int language plpgsql security definer set search_path = public as $$
declare v_count int;
begin
  perform private.assert_staff();
  insert into public.notifications (user_id, title, body, type, channels)
  select id, p_title, p_body, 'announcement', p_channels from public.profiles
  where role = 'member' and (not p_only_active or status = 'active');
  get diagnostics v_count = row_count;
  return v_count;
end $$;

create or replace function public.mark_all_notifications_read()
returns void language sql security definer set search_path = public as $$
  update public.notifications set read_at = now() where user_id = auth.uid() and read_at is null
$$;

-- =====================================================================
-- Tableau de bord (personnel)
-- =====================================================================
create or replace function public.dashboard_stats()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v jsonb;
begin
  perform private.assert_staff();
  select jsonb_build_object(
    'members_active',  (select count(*) from profiles where role='member' and status='active'),
    'members_pending', (select count(*) from profiles where role='member' and status='pending'),
    'savings_cdf',     (select coalesce(sum(balance),0) from savings_accounts where currency='CDF'),
    'savings_usd',     (select coalesce(sum(balance),0) from savings_accounts where currency='USD'),
    'loans_pending',   (select count(*) from loans where status in ('pending','under_review')),
    'loans_approved',  (select count(*) from loans where status = 'approved'),
    'loans_active',    (select count(*) from loans where status in ('active','defaulted')),
    'outstanding_usd', (select coalesce(sum(total_due-amount_paid),0) from loans where status in ('active','defaulted') and currency='USD'),
    'outstanding_cdf', (select coalesce(sum(total_due-amount_paid),0) from loans where status in ('active','defaulted') and currency='CDF'),
    'overdue_count',   (select count(distinct loan_id) from loan_installments where status='overdue'),
    'overdue_usd',     (select coalesce(sum(i.amount_due-i.amount_paid),0) from loan_installments i join loans l on l.id=i.loan_id where i.status='overdue' and l.currency='USD'),
    'overdue_cdf',     (select coalesce(sum(i.amount_due-i.amount_paid),0) from loan_installments i join loans l on l.id=i.loan_id where i.status='overdue' and l.currency='CDF'),
    'monthly', (
      select coalesce(jsonb_agg(m order by m->>'month'), '[]'::jsonb) from (
        select jsonb_build_object(
          'month', to_char(d, 'YYYY-MM'),
          'deposits_usd', coalesce((select sum(amount) from transactions where type='deposit' and currency='USD' and date_trunc('month',created_at)=d),0),
          'repayments_usd', coalesce((select sum(amount) from transactions where type='loan_repayment' and currency='USD' and date_trunc('month',created_at)=d),0),
          'disbursed_usd', coalesce((select sum(amount) from transactions where type='loan_disbursement' and currency='USD' and date_trunc('month',created_at)=d),0)
        ) m
        from generate_series(date_trunc('month', now()) - interval '5 months', date_trunc('month', now()), interval '1 month') d
      ) s
    )
  ) into v;
  return v;
end $$;

-- =====================================================================
-- Tâche quotidienne : retards + rappels d'échéance
-- =====================================================================
create or replace function private.run_daily_jobs()
returns void language plpgsql security definer set search_path = public as $$
declare r record;
begin
  -- 1. Rappel J-3
  for r in
    select i.*, l.member_id, l.loan_number, l.currency from loan_installments i
    join loans l on l.id = i.loan_id
    where i.status in ('pending','partial') and i.due_date = current_date + 3 and l.status = 'active'
  loop
    perform private.notify(r.member_id, 'Rappel d''échéance',
      'Votre échéance n°' || r.number || ' du crédit ' || r.loan_number || ' (' ||
      public.fmt_money(r.amount_due - r.amount_paid, r.currency) || ') arrive le ' || to_char(r.due_date,'DD/MM/YYYY') || '.',
      'reminder', jsonb_build_object('loan_id', r.loan_id));
  end loop;

  -- 2. Rappel jour J
  for r in
    select i.*, l.member_id, l.loan_number, l.currency from loan_installments i
    join loans l on l.id = i.loan_id
    where i.status in ('pending','partial') and i.due_date = current_date and l.status = 'active'
  loop
    perform private.notify(r.member_id, 'Échéance aujourd''hui',
      'Votre échéance de ' || public.fmt_money(r.amount_due - r.amount_paid, r.currency) || ' (crédit ' || r.loan_number ||
      ') est due aujourd''hui. Payez directement depuis l''application.', 'reminder', jsonb_build_object('loan_id', r.loan_id));
  end loop;

  -- 3. Passage en retard
  for r in
    update loan_installments i set status = 'overdue'
    from loans l
    where l.id = i.loan_id and i.status in ('pending','partial') and i.due_date < current_date
    returning i.*, l.member_id, l.loan_number, l.currency
  loop
    perform private.notify(r.member_id, 'Échéance en retard ⚠️',
      'Votre échéance n°' || r.number || ' du crédit ' || r.loan_number || ' (' ||
      public.fmt_money(r.amount_due - r.amount_paid, r.currency) || ') est en retard. Merci de régulariser rapidement.',
      'overdue', jsonb_build_object('loan_id', r.loan_id));
  end loop;

  -- 4. Crédits en souffrance (> 30 jours de retard)
  update loans l set status = 'defaulted'
  where l.status = 'active' and exists (
    select 1 from loan_installments i where i.loan_id = l.id and i.status = 'overdue' and i.due_date < current_date - 30);

  -- 5. Paiements abandonnés
  update payments set status = 'expired'
  where status in ('pending','processing') and created_at < now() - interval '1 day';
end $$;

select cron.schedule('goma-cash-daily', '0 7 * * *', $$select private.run_daily_jobs()$$);

-- =====================================================================
-- Envoi des notifications vers l'Edge Function (pg_net)
-- =====================================================================
create or replace function private.dispatch_notification()
returns trigger language plpgsql security definer set search_path = public, private as $$
declare v_url text; v_secret text;
begin
  select value into v_url from private.config where key = 'functions_url';
  select value into v_secret from private.config where key = 'webhook_secret';
  if v_url is null or v_secret is null then return new; end if;
  if array_length(new.channels, 1) is null then return new; end if;

  perform net.http_post(
    url := v_url || '/send-notification',
    body := jsonb_build_object('notification_id', new.id),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-webhook-secret', v_secret),
    timeout_milliseconds := 10000
  );
  return new;
end $$;

create trigger trg_notifications_dispatch after insert on public.notifications
  for each row execute function private.dispatch_notification();

-- =====================================================================
-- Row Level Security
-- =====================================================================
alter table public.profiles          enable row level security;
alter table public.savings_accounts  enable row level security;
alter table public.loan_products     enable row level security;
alter table public.loans             enable row level security;
alter table public.loan_documents    enable row level security;
alter table public.loan_installments enable row level security;
alter table public.payments          enable row level security;
alter table public.transactions      enable row level security;
alter table public.notifications     enable row level security;
alter table public.device_tokens     enable row level security;

-- profils
create policy "profil: lecture" on public.profiles for select using (id = auth.uid() or public.is_staff());
create policy "profil: modification" on public.profiles for update using (id = auth.uid() or public.is_staff());

-- comptes
create policy "comptes: lecture" on public.savings_accounts for select using (member_id = auth.uid() or public.is_staff());

-- produits
create policy "produits: lecture" on public.loan_products for select using (is_active or public.is_staff());
create policy "produits: gestion" on public.loan_products for all using (public.is_admin()) with check (public.is_admin());

-- crédits
create policy "crédits: lecture" on public.loans for select using (member_id = auth.uid() or public.is_staff());

-- documents
create policy "docs: lecture" on public.loan_documents for select using (
  public.is_staff() or exists (select 1 from public.loans l where l.id = loan_id and l.member_id = auth.uid()));
create policy "docs: ajout" on public.loan_documents for insert with check (
  public.is_staff() or exists (select 1 from public.loans l where l.id = loan_id and l.member_id = auth.uid()));
create policy "docs: suppression" on public.loan_documents for delete using (
  public.is_staff() or exists (select 1 from public.loans l where l.id = loan_id and l.member_id = auth.uid() and l.status in ('pending','under_review')));

-- échéances
create policy "échéances: lecture" on public.loan_installments for select using (
  public.is_staff() or exists (select 1 from public.loans l where l.id = loan_id and l.member_id = auth.uid()));

-- paiements / transactions
create policy "paiements: lecture" on public.payments for select using (member_id = auth.uid() or public.is_staff());
create policy "transactions: lecture" on public.transactions for select using (member_id = auth.uid() or public.is_staff());

-- notifications
create policy "notifs: lecture" on public.notifications for select using (user_id = auth.uid());
create policy "notifs: lu" on public.notifications for update using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "notifs: suppression" on public.notifications for delete using (user_id = auth.uid());

-- appareils
create policy "tokens: gestion" on public.device_tokens for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Les fonctions privées ne sont pas appelables depuis l'API
revoke all on schema private from public, anon, authenticated;

-- =====================================================================
-- Realtime
-- =====================================================================
alter publication supabase_realtime add table public.notifications;
alter publication supabase_realtime add table public.payments;
alter publication supabase_realtime add table public.savings_accounts;
alter publication supabase_realtime add table public.loans;
alter publication supabase_realtime add table public.profiles;

-- =====================================================================
-- Storage : avatars (public), documents (privé)
-- Arborescence : <user_id>/<fichier>
-- =====================================================================
insert into storage.buckets (id, name, public, file_size_limit)
values ('avatars', 'avatars', true, 5242880),
       ('documents', 'documents', false, 10485760)
on conflict (id) do nothing;

create policy "avatars: lecture" on storage.objects for select using (bucket_id = 'avatars');
create policy "avatars: écriture" on storage.objects for insert with check (
  bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "avatars: maj" on storage.objects for update using (
  bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "avatars: suppression" on storage.objects for delete using (
  bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

create policy "documents: lecture" on storage.objects for select using (
  bucket_id = 'documents' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_staff()));
create policy "documents: écriture" on storage.objects for insert with check (
  bucket_id = 'documents' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_staff()));
create policy "documents: suppression" on storage.objects for delete using (
  bucket_id = 'documents' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_staff()));
