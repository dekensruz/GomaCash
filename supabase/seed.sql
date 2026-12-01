-- Produits de crédit de démonstration
insert into public.loan_products (name, description, currency, monthly_rate, min_amount, max_amount, min_months, max_months, fee_percent, min_savings_percent)
values
  ('Crédit Petit Commerce', 'Fonds de roulement pour vendeurs et petits commerçants.', 'USD', 2.5, 50, 1500, 1, 12, 2, 10),
  ('Crédit Agricole', 'Intrants, semences et petit matériel agricole.', 'USD', 2.0, 100, 3000, 3, 18, 1.5, 10),
  ('Crédit Scolaire', 'Frais scolaires et universitaires.', 'USD', 1.5, 50, 1000, 1, 10, 1, 0),
  ('Crédit Express FC', 'Petit crédit rapide en francs congolais.', 'CDF', 3.0, 50000, 1000000, 1, 6, 2, 0)
on conflict do nothing;
