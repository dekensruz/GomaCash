-- Raison lisible d'un paiement non abouti (ex. solde Orange Money insuffisant :
-- l'opérateur n'envoie alors aucune demande USSD au téléphone).
alter table public.payments add column if not exists failure_reason text;

create or replace function private.on_payment_status()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_name text;
begin
  if new.status is distinct from old.status then
    if new.status in ('failed','cancelled','expired') then
      perform private.notify(new.member_id, 'Paiement non abouti',
        'Votre paiement de ' || public.fmt_money(new.amount, new.currency) || ' via ' || new.provider ||
        ' n''a pas abouti. ' ||
        coalesce(new.failure_reason, case new.status when 'failed' then 'Il a été refusé par l''opérateur.'
                                                    when 'cancelled' then 'Il a été annulé.'
                                                    else 'Aucune confirmation reçue à temps.' end) ||
        ' Aucun montant n''a été débité. Réf. ' || new.reference,
        'payment', jsonb_build_object('payment_id', new.id));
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
