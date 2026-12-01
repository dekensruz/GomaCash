-- =====================================================================
-- Goma Cash — v2
--  * Push sans Firebase : suppression des jetons FCM (notifications
--    affichées par l'app via Realtime + tâche de fond)
--  * Alertes au personnel (nouvelle adhésion, demande de crédit, paiement…)
--  * Notifications sur tous les canaux pour chaque action
--  * Caisse (ouverture / clôture, écarts)
--  * Statistiques et compteurs de badges
-- =====================================================================

drop table if exists public.device_tokens;

-- ---------------------------------------------------------------------
-- Alerte à tout le personnel (ou aux administrateurs seulement)
-- ---------------------------------------------------------------------
create or replace function private.notify_staff(
  p_title text, p_body text, p_type text default 'staff',
  p_data jsonb default '{}'::jsonb, p_channels text[] default array['push','email','whatsapp'],
  p_admins_only boolean default false)
returns int language plpgsql security definer set search_path = public as $$
declare v_count int;
begin
  insert into public.notifications (user_id, title, body, type, data, channels)
  select id, p_title, p_body, p_type, p_data, p_channels from public.profiles
  where status = 'active'
    and ((p_admins_only and role = 'admin') or (not p_admins_only and role in ('agent','admin')));
  get diagnostics v_count = row_count;
  return v_count;
end $$;

-- ---------------------------------------------------------------------
-- Inscription : accusé de réception au membre + alerte au personnel
-- ---------------------------------------------------------------------
create or replace function private.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_name text := coalesce(new.raw_user_meta_data->>'full_name', '');
begin
  insert into public.profiles (id, email, full_name, phone)
  values (new.id, new.email, v_name, coalesce(new.raw_user_meta_data->>'phone', new.phone))
  on conflict (id) do nothing;

  if coalesce((new.raw_user_meta_data->>'created_by_staff')::boolean, false) = false then
    perform private.notify(new.id, 'Demande d''adhésion reçue',
      'Bonjour ' || coalesce(nullif(v_name,''), 'cher membre') ||
      ', votre demande d''adhésion à Goma Cash a bien été reçue. Un agent va la vérifier ; vous serez notifié dès sa validation.',
      'account');
    perform private.notify_staff('Nouvelle demande d''adhésion',
      coalesce(nullif(v_name,''), new.email) || ' souhaite devenir membre. Vérifiez son identité puis validez son adhésion.',
      'staff_member', jsonb_build_object('member_id', new.id));
  end if;
  return new;
end $$;

-- ---------------------------------------------------------------------
-- Crédits : alertes au personnel + tous les canaux
-- ---------------------------------------------------------------------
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
  where member_id = auth.uid() and status in ('pending','under_review','approved','active','defaulted');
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
    ' sur ' || p_months || ' mois est en cours de traitement. Nous vous informerons de la décision.', 'loan',
    jsonb_build_object('loan_id', v_loan.id));
  perform private.notify_staff('Nouvelle demande de crédit',
    v_prof.full_name || ' (' || v_prof.member_number || ') demande ' || public.fmt_money(p_amount, v_prod.currency) ||
    ' — ' || v_prod.name || ', ' || p_months || ' mois. Réf. ' || v_loan.loan_number || '.',
    'staff_loan', jsonb_build_object('loan_id', v_loan.id));
  return v_loan;
end $$;

create or replace function public.cancel_loan_request(p_loan uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_loan public.loans; v_name text;
begin
  update public.loans set status = 'cancelled'
  where id = p_loan and member_id = auth.uid() and status in ('pending','under_review')
  returning * into v_loan;
  if not found then raise exception 'Cette demande ne peut plus être annulée'; end if;
  select full_name into v_name from public.profiles where id = v_loan.member_id;
  perform private.notify(v_loan.member_id, 'Demande annulée',
    'Votre demande de crédit ' || v_loan.loan_number || ' a été annulée.', 'loan', jsonb_build_object('loan_id', v_loan.id));
  perform private.notify_staff('Demande de crédit annulée',
    v_name || ' a annulé sa demande ' || v_loan.loan_number || '.', 'staff_loan',
    jsonb_build_object('loan_id', v_loan.id), array['push']);
end $$;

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
      ' est approuvé. Le décaissement sera effectué sous peu.' || coalesce(' Note : ' || p_note, ''),
      'loan', jsonb_build_object('loan_id', v_loan.id));
  elsif p_decision = 'rejected' then
    perform private.notify(v_loan.member_id, 'Demande de crédit refusée',
      'Votre demande ' || v_loan.loan_number || ' n''a pas été retenue.' ||
      coalesce(' Motif : ' || p_note, ''), 'loan', jsonb_build_object('loan_id', v_loan.id));
  else
    perform private.notify(v_loan.member_id, 'Demande en analyse',
      'Votre demande ' || v_loan.loan_number || ' est en cours d''analyse par notre comité de crédit.', 'loan',
      jsonb_build_object('loan_id', v_loan.id));
  end if;
  return v_loan;
end $$;

-- Décaissement : virement interne vers l'épargne (pas un mouvement de caisse)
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
    v_principal := case when i = v_loan.duration_months then v_balance else v_loan.installment - v_interest end;
    insert into public.loan_installments (loan_id, number, due_date, principal, interest, amount_due)
    values (p_loan, i, (v_first + ((i-1) || ' months')::interval)::date, v_principal, v_interest, v_principal + v_interest);
    v_balance := v_balance - v_principal;
  end loop;

  update public.loans set
    status = 'active', disbursed_at = now(), disbursed_by = auth.uid(), first_due_date = v_first,
    total_due = (select sum(amount_due) from public.loan_installments where loan_id = p_loan),
    total_interest = (select sum(interest) from public.loan_installments where loan_id = p_loan)
  where id = p_loan returning * into v_loan;

  perform private.post_account_movement(v_acc, 'loan_disbursement', v_loan.amount, 'savings',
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

-- =====================================================================
-- Caisse
-- =====================================================================
create table if not exists public.cash_sessions (
  id           uuid primary key default gen_random_uuid(),
  agent_id     uuid not null references public.profiles(id),
  opened_at    timestamptz not null default now(),
  closed_at    timestamptz,
  opening_cdf  numeric(14,2) not null default 0,
  opening_usd  numeric(14,2) not null default 0,
  expected_cdf numeric(14,2),
  expected_usd numeric(14,2),
  counted_cdf  numeric(14,2),
  counted_usd  numeric(14,2),
  note         text
);
create unique index if not exists cash_sessions_one_open on public.cash_sessions (agent_id) where closed_at is null;
create index if not exists cash_sessions_opened on public.cash_sessions (opened_at desc);

alter table public.cash_sessions enable row level security;
create policy "caisse: lecture" on public.cash_sessions for select using (public.is_staff());

-- Totaux espèces d'un agent sur une période
create or replace function private.cash_totals(p_agent uuid, p_from timestamptz, p_to timestamptz)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_object_agg(c.cur, jsonb_build_object(
    'cash_in',  coalesce((select sum(amount) from transactions t where t.performed_by = p_agent and t.method = 'cash'
                  and t.currency = c.cur::public.currency_code and t.type in ('deposit','loan_repayment')
                  and t.created_at >= p_from and t.created_at < p_to), 0),
    'cash_out', coalesce((select sum(amount) from transactions t where t.performed_by = p_agent and t.method = 'cash'
                  and t.currency = c.cur::public.currency_code and t.type = 'withdrawal'
                  and t.created_at >= p_from and t.created_at < p_to), 0),
    'deposits', coalesce((select sum(amount) from transactions t where t.performed_by = p_agent and t.method = 'cash'
                  and t.currency = c.cur::public.currency_code and t.type = 'deposit'
                  and t.created_at >= p_from and t.created_at < p_to), 0),
    'repayments', coalesce((select sum(amount) from transactions t where t.performed_by = p_agent and t.method = 'cash'
                  and t.currency = c.cur::public.currency_code and t.type = 'loan_repayment'
                  and t.created_at >= p_from and t.created_at < p_to), 0),
    'count', (select count(*) from transactions t where t.performed_by = p_agent and t.method = 'cash'
                  and t.currency = c.cur::public.currency_code and t.created_at >= p_from and t.created_at < p_to)
  ))
  from (values ('CDF'), ('USD')) c(cur)
$$;

create or replace function private.assert_cash_open()
returns void language plpgsql stable security definer set search_path = public as $$
begin
  if not exists (select 1 from public.cash_sessions where agent_id = auth.uid() and closed_at is null) then
    raise exception 'Ouvrez votre caisse avant d''enregistrer une opération en espèces (menu Caisse)';
  end if;
end $$;

create or replace function public.open_cash_session(p_opening_cdf numeric default 0, p_opening_usd numeric default 0)
returns public.cash_sessions language plpgsql security definer set search_path = public as $$
declare v public.cash_sessions;
begin
  perform private.assert_staff();
  if exists (select 1 from public.cash_sessions where agent_id = auth.uid() and closed_at is null) then
    raise exception 'Votre caisse est déjà ouverte';
  end if;
  if p_opening_cdf < 0 or p_opening_usd < 0 then raise exception 'Fonds de caisse invalide'; end if;
  insert into public.cash_sessions (agent_id, opening_cdf, opening_usd)
  values (auth.uid(), p_opening_cdf, p_opening_usd) returning * into v;
  return v;
end $$;

create or replace function public.cash_session_summary(p_session uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v public.cash_sessions; t jsonb; v_agent text;
begin
  perform private.assert_staff();
  if p_session is null then
    select * into v from public.cash_sessions where agent_id = auth.uid() and closed_at is null;
    if not found then return null; end if;
  else
    select * into v from public.cash_sessions where id = p_session;
    if not found then raise exception 'Session de caisse introuvable'; end if;
  end if;
  select full_name into v_agent from public.profiles where id = v.agent_id;
  t := private.cash_totals(v.agent_id, v.opened_at, coalesce(v.closed_at, now() + interval '1 second'));
  return jsonb_build_object(
    'session', to_jsonb(v),
    'agent_name', v_agent,
    'totals', t,
    'expected_cdf', v.opening_cdf + (t->'CDF'->>'cash_in')::numeric - (t->'CDF'->>'cash_out')::numeric,
    'expected_usd', v.opening_usd + (t->'USD'->>'cash_in')::numeric - (t->'USD'->>'cash_out')::numeric
  );
end $$;

create or replace function public.close_cash_session(p_counted_cdf numeric, p_counted_usd numeric, p_note text default null)
returns public.cash_sessions language plpgsql security definer set search_path = public as $$
declare v public.cash_sessions; s jsonb; v_name text; d_cdf numeric; d_usd numeric;
begin
  perform private.assert_staff();
  s := public.cash_session_summary(null);
  if s is null then raise exception 'Aucune caisse ouverte'; end if;

  update public.cash_sessions set
    closed_at = now(),
    expected_cdf = (s->>'expected_cdf')::numeric,
    expected_usd = (s->>'expected_usd')::numeric,
    counted_cdf = p_counted_cdf,
    counted_usd = p_counted_usd,
    note = p_note
  where id = (s->'session'->>'id')::uuid returning * into v;

  d_cdf := v.counted_cdf - v.expected_cdf;
  d_usd := v.counted_usd - v.expected_usd;
  if d_cdf <> 0 or d_usd <> 0 then
    select full_name into v_name from public.profiles where id = v.agent_id;
    perform private.notify_staff('Écart de caisse',
      'Caisse de ' || v_name || ' clôturée avec un écart : ' ||
      public.fmt_money(d_usd, 'USD') || ' et ' || public.fmt_money(d_cdf, 'CDF') || '.' || coalesce(' Note : ' || p_note, ''),
      'staff_cash', jsonb_build_object('session_id', v.id), array['push','email','whatsapp'], true);
  end if;
  return v;
end $$;

-- Opérations en espèces : caisse ouverte obligatoire
create or replace function public.staff_deposit(p_account uuid, p_amount numeric, p_description text default null)
returns public.transactions language plpgsql security definer set search_path = public as $$
declare v_tx public.transactions;
begin
  perform private.assert_staff();
  perform private.assert_cash_open();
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
  perform private.assert_cash_open();
  v_tx := private.post_account_movement(p_account, 'withdrawal', p_amount, 'cash', coalesce(p_description, 'Retrait au guichet'), null, null, auth.uid());
  perform private.notify(v_tx.member_id, 'Retrait effectué',
    'Un retrait de ' || public.fmt_money(v_tx.amount, v_tx.currency) || ' a été effectué sur votre compte. Nouveau solde : ' ||
    public.fmt_money(v_tx.balance_after, v_tx.currency) || '. Réf. ' || v_tx.reference ||
    '. Si vous n''êtes pas à l''origine de cette opération, contactez immédiatement votre agence.', 'transaction',
    jsonb_build_object('transaction_id', v_tx.id));
  return v_tx;
end $$;

create or replace function public.staff_repay_loan(p_loan uuid, p_amount numeric)
returns public.loans language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_staff();
  perform private.assert_cash_open();
  return private.apply_loan_repayment(p_loan, p_amount, 'cash', null, auth.uid());
end $$;

-- =====================================================================
-- Paiements MaishaPay : échec → membre ; succès → personnel
-- =====================================================================
create or replace function private.on_payment_status()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_name text;
begin
  if new.status is distinct from old.status then
    if new.status in ('failed','cancelled','expired') then
      perform private.notify(new.member_id, 'Paiement non abouti',
        'Votre paiement de ' || public.fmt_money(new.amount, new.currency) || ' via ' || new.provider ||
        ' n''a pas abouti (' || case new.status when 'failed' then 'refusé' when 'cancelled' then 'annulé' else 'expiré' end ||
        '). Aucun montant n''a été débité. Réf. ' || new.reference, 'payment', jsonb_build_object('payment_id', new.id));
    elsif new.status = 'success' then
      select full_name into v_name from public.profiles where id = new.member_id;
      perform private.notify_staff('Paiement MaishaPay reçu',
        v_name || ' a payé ' || public.fmt_money(new.amount, new.currency) || ' via ' || new.provider ||
        case when new.purpose = 'deposit' then ' (dépôt d''épargne).' else ' (remboursement de crédit).' end,
        'staff_payment', jsonb_build_object('payment_id', new.id, 'loan_id', new.loan_id), array['push']);
    end if;
  end if;
  return new;
end $$;

drop trigger if exists trg_payments_status on public.payments;
create trigger trg_payments_status after update of status on public.payments
  for each row execute function private.on_payment_status();

-- =====================================================================
-- Tâche quotidienne (avec récapitulatif pour le personnel)
-- =====================================================================
create or replace function private.run_daily_jobs()
returns void language plpgsql security definer set search_path = public as $$
declare r record; v_new_overdue int := 0;
begin
  for r in
    select i.*, l.member_id, l.loan_number, l.currency from loan_installments i
    join loans l on l.id = i.loan_id
    where i.status in ('pending','partial') and i.due_date = current_date + 3 and l.status in ('active','defaulted')
  loop
    perform private.notify(r.member_id, 'Rappel d''échéance',
      'Votre échéance n°' || r.number || ' du crédit ' || r.loan_number || ' (' ||
      public.fmt_money(r.amount_due - r.amount_paid, r.currency) || ') arrive le ' || to_char(r.due_date,'DD/MM/YYYY') || '.',
      'reminder', jsonb_build_object('loan_id', r.loan_id));
  end loop;

  for r in
    select i.*, l.member_id, l.loan_number, l.currency from loan_installments i
    join loans l on l.id = i.loan_id
    where i.status in ('pending','partial') and i.due_date = current_date and l.status in ('active','defaulted')
  loop
    perform private.notify(r.member_id, 'Échéance aujourd''hui',
      'Votre échéance de ' || public.fmt_money(r.amount_due - r.amount_paid, r.currency) || ' (crédit ' || r.loan_number ||
      ') est due aujourd''hui. Payez directement depuis l''application.', 'reminder', jsonb_build_object('loan_id', r.loan_id));
  end loop;

  for r in
    update loan_installments i set status = 'overdue'
    from loans l
    where l.id = i.loan_id and i.status in ('pending','partial') and i.due_date < current_date
    returning i.*, l.member_id, l.loan_number, l.currency
  loop
    v_new_overdue := v_new_overdue + 1;
    perform private.notify(r.member_id, 'Échéance en retard ⚠️',
      'Votre échéance n°' || r.number || ' du crédit ' || r.loan_number || ' (' ||
      public.fmt_money(r.amount_due - r.amount_paid, r.currency) || ') est en retard. Merci de régulariser rapidement.',
      'overdue', jsonb_build_object('loan_id', r.loan_id));
  end loop;

  update loans l set status = 'defaulted'
  where l.status = 'active' and exists (
    select 1 from loan_installments i where i.loan_id = l.id and i.status = 'overdue' and i.due_date < current_date - 30);

  update payments set status = 'expired'
  where status in ('pending','processing') and created_at < now() - interval '1 day';

  if v_new_overdue > 0 then
    perform private.notify_staff('Nouveaux impayés',
      v_new_overdue || ' échéance(s) sont passées en retard aujourd''hui. Consultez le tableau de bord pour relancer les membres.',
      'staff_overdue', '{}'::jsonb, array['push','email']);
  end if;
end $$;

-- =====================================================================
-- Compteurs pour les badges
-- =====================================================================
create or replace function public.badge_counts()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_role public.user_role; v jsonb;
begin
  select role into v_role from public.profiles where id = auth.uid();
  v := jsonb_build_object('unread', (select count(*) from notifications where user_id = auth.uid() and read_at is null));
  if v_role in ('agent','admin') then
    v := v || jsonb_build_object(
      'pending_members', (select count(*) from profiles where role = 'member' and status = 'pending'),
      'pending_loans',   (select count(*) from loans where status in ('pending','under_review')),
      'approved_loans',  (select count(*) from loans where status = 'approved'),
      'overdue_loans',   (select count(distinct loan_id) from loan_installments where status = 'overdue'),
      'cash_open',       exists (select 1 from cash_sessions where agent_id = auth.uid() and closed_at is null),
      'payments_pending',(select count(*) from payments where status in ('pending','processing'))
    );
  else
    v := v || jsonb_build_object(
      'due_installments', (select count(*) from loan_installments i join loans l on l.id = i.loan_id
                           where l.member_id = auth.uid() and l.status in ('active','defaulted')
                             and i.status <> 'paid' and i.due_date <= current_date + 3),
      'open_requests',    (select count(*) from loans where member_id = auth.uid() and status in ('pending','under_review','approved'))
    );
  end if;
  return v;
end $$;

-- =====================================================================
-- Rapport statistique sur une période
-- =====================================================================
create or replace function public.stats_report(p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_from timestamptz := p_from::timestamptz;
  v_to   timestamptz := (p_to + 1)::timestamptz;
  v_unit text := case when p_to - p_from > 62 then 'month' else 'day' end;
  v jsonb;
begin
  perform private.assert_staff();
  select jsonb_build_object(
    'from', p_from, 'to', p_to, 'unit', v_unit,
    'totals', (
      select jsonb_object_agg(cur, obj) from (
        select c.cur, jsonb_build_object(
          'deposits',    coalesce(sum(t.amount) filter (where t.type = 'deposit'), 0),
          'withdrawals', coalesce(sum(t.amount) filter (where t.type = 'withdrawal'), 0),
          'disbursed',   coalesce(sum(t.amount) filter (where t.type = 'loan_disbursement'), 0),
          'repaid',      coalesce(sum(t.amount) filter (where t.type = 'loan_repayment'), 0),
          'fees',        coalesce(sum(t.amount) filter (where t.type = 'fee'), 0),
          'mobile_money',coalesce(sum(t.amount) filter (where t.method in ('mobile_money','card')), 0),
          'cash',        coalesce(sum(t.amount) filter (where t.method = 'cash'), 0),
          'count',       count(t.id)) obj
        from (values ('CDF'), ('USD')) c(cur)
        left join transactions t on t.currency = c.cur::public.currency_code and t.created_at >= v_from and t.created_at < v_to
        group by c.cur
      ) s
    ),
    'portfolio', (
      select jsonb_object_agg(c.cur, jsonb_build_object(
        'outstanding', coalesce((select sum(total_due - amount_paid) from loans
                          where status in ('active','defaulted') and currency = c.cur::public.currency_code), 0),
        'overdue',     coalesce((select sum(i.amount_due - i.amount_paid) from loan_installments i join loans l on l.id = i.loan_id
                          where i.status = 'overdue' and l.currency = c.cur::public.currency_code), 0),
        'par30',       coalesce((select sum(l.total_due - l.amount_paid) from loans l
                          where l.status in ('active','defaulted') and l.currency = c.cur::public.currency_code
                            and exists (select 1 from loan_installments i where i.loan_id = l.id and i.status = 'overdue'
                                        and i.due_date < current_date - 30)), 0),
        'savings',     coalesce((select sum(balance) from savings_accounts where currency = c.cur::public.currency_code), 0)))
      from (values ('CDF'), ('USD')) c(cur)
    ),
    'counts', jsonb_build_object(
      'new_members',   (select count(*) from profiles where role = 'member' and created_at >= v_from and created_at < v_to),
      'members_total', (select count(*) from profiles where role = 'member' and status = 'active'),
      'loan_requests', (select count(*) from loans where created_at >= v_from and created_at < v_to),
      'approved',      (select count(*) from loans where reviewed_at >= v_from and reviewed_at < v_to
                          and status in ('approved','active','completed','defaulted')),
      'rejected',      (select count(*) from loans where reviewed_at >= v_from and reviewed_at < v_to and status = 'rejected'),
      'disbursed',     (select count(*) from loans where disbursed_at >= v_from and disbursed_at < v_to),
      'completed',     (select count(*) from loans where completed_at >= v_from and completed_at < v_to)
    ),
    'repayment_rate', (
      select case when coalesce(sum(amount_due),0) = 0 then null
        else round(100 * sum(least(amount_paid, amount_due)) / sum(amount_due), 1) end
      from loan_installments where due_date >= p_from and due_date <= least(p_to, current_date)
    ),
    'by_status', (select coalesce(jsonb_object_agg(status, n), '{}'::jsonb)
                  from (select status::text, count(*) n from loans group by status) s),
    'by_product', (select coalesce(jsonb_agg(x order by (x->>'count')::int desc), '[]'::jsonb) from (
                    select jsonb_build_object('name', p.name, 'currency', p.currency,
                      'count', count(l.id), 'amount', coalesce(sum(l.amount), 0),
                      'amount_usd', case when p.currency = 'USD' then coalesce(sum(l.amount),0) else 0 end) x
                    from loan_products p left join loans l on l.product_id = p.id
                      and l.disbursed_at >= v_from and l.disbursed_at < v_to
                    group by p.id) s),
    'series', (select coalesce(jsonb_agg(x order by x->>'period'), '[]'::jsonb) from (
                 select jsonb_build_object(
                   'period', to_char(d, 'YYYY-MM-DD'),
                   'deposits_usd',  coalesce(sum(t.amount) filter (where t.type='deposit' and t.currency='USD'), 0),
                   'withdrawals_usd', coalesce(sum(t.amount) filter (where t.type='withdrawal' and t.currency='USD'), 0),
                   'repaid_usd',    coalesce(sum(t.amount) filter (where t.type='loan_repayment' and t.currency='USD'), 0),
                   'disbursed_usd', coalesce(sum(t.amount) filter (where t.type='loan_disbursement' and t.currency='USD'), 0),
                   'deposits_cdf',  coalesce(sum(t.amount) filter (where t.type='deposit' and t.currency='CDF'), 0),
                   'withdrawals_cdf', coalesce(sum(t.amount) filter (where t.type='withdrawal' and t.currency='CDF'), 0),
                   'repaid_cdf',    coalesce(sum(t.amount) filter (where t.type='loan_repayment' and t.currency='CDF'), 0),
                   'disbursed_cdf', coalesce(sum(t.amount) filter (where t.type='loan_disbursement' and t.currency='CDF'), 0)) x
                 from generate_series(date_trunc(v_unit, v_from), date_trunc(v_unit, v_to - interval '1 second'),
                                      ('1 ' || v_unit)::interval) d
                 left join transactions t on date_trunc(v_unit, t.created_at) = d
                   and t.created_at >= v_from and t.created_at < v_to
                 group by d) s)
  ) into v;
  return v;
end $$;
