// Initie un paiement MaishaPay (dépôt d'épargne ou remboursement de crédit).
// Corps : { purpose: "deposit"|"loan_repayment", account_id?, loan_id?, amount, channel: "MOBILEMONEY"|"CARD",
//           provider: "AIRTEL"|"ORANGE"|"MPESA"|"AFRICELL"|"VISA"|"MASTERCARD", phone? }
import { adminClient, env, handle, HttpError, json, normalizePhone, requireUser } from "../_shared/http.ts";
import { initCard, initMobileMoney } from "../_shared/maishapay.ts";

const MOBILE = ["AIRTEL", "ORANGE", "MPESA", "AFRICELL", "VODACOM"];
const CARDS = ["VISA", "MASTERCARD"];

Deno.serve(handle(async (req) => {
  const { profile } = await requireUser(req);
  if (profile.status !== "active") throw new HttpError("Votre compte doit être actif pour effectuer un paiement", 403);

  const body = await req.json();
  const amount = Number(body.amount);
  const channel = String(body.channel ?? "MOBILEMONEY").toUpperCase();
  const provider = String(body.provider ?? "").toUpperCase();
  if (!(amount > 0)) throw new HttpError("Montant invalide");
  if (channel === "MOBILEMONEY" && !MOBILE.includes(provider)) throw new HttpError("Opérateur Mobile Money invalide");
  if (channel === "CARD" && !CARDS.includes(provider)) throw new HttpError("Type de carte invalide");
  if (!["MOBILEMONEY", "CARD"].includes(channel)) throw new HttpError("Canal invalide");

  const db = adminClient();
  let currency: string;
  const row: Record<string, unknown> = {
    member_id: profile.id, purpose: body.purpose, amount, channel, provider,
  };

  if (body.purpose === "deposit") {
    const { data: acc } = await db.from("savings_accounts").select("*").eq("id", body.account_id).single();
    if (!acc || acc.member_id !== profile.id) throw new HttpError("Compte introuvable", 404);
    if (!acc.is_active) throw new HttpError("Compte inactif");
    currency = acc.currency;
    row.account_id = acc.id;
  } else if (body.purpose === "loan_repayment") {
    const { data: loan } = await db.from("loans").select("*").eq("id", body.loan_id).single();
    if (!loan || loan.member_id !== profile.id) throw new HttpError("Crédit introuvable", 404);
    if (!["active", "defaulted"].includes(loan.status)) throw new HttpError("Ce crédit n'est pas en remboursement");
    const remaining = Number(loan.total_due) - Number(loan.amount_paid);
    if (amount > remaining + 0.009) throw new HttpError(`Le montant dépasse le reste à payer (${remaining.toFixed(2)} ${loan.currency})`);
    currency = loan.currency;
    row.loan_id = loan.id;
  } else {
    throw new HttpError("Objet du paiement invalide");
  }
  if (channel === "CARD" && currency !== "USD") throw new HttpError("Le paiement par carte n'est disponible qu'en USD");

  const phone = normalizePhone(body.phone ?? profile.phone);
  if (channel === "MOBILEMONEY" && !phone) throw new HttpError("Numéro de téléphone invalide");
  row.currency = currency;
  row.phone = phone ? `+${phone}` : null;

  const { data: payment, error } = await db.from("payments").insert(row).select().single();
  if (error) throw new HttpError(error.message, 500);

  const callbackUrl = `${env("SUPABASE_URL")}/functions/v1/maishapay-callback`;
  const customer = { fullName: profile.full_name || "Client Goma Cash", email: profile.email, phone: row.phone as string, address: profile.address };

  const result = channel === "CARD"
    ? await initCard({ reference: payment.reference, amount, currency, provider, callbackUrl, customer })
    : await initMobileMoney({ reference: payment.reference, amount, currency, provider, walletId: row.phone as string, callbackUrl, customer });

  const { data: updated } = await db.from("payments").update({
    status: result.ok ? (result.status === "success" ? "processing" : result.status) : "failed",
    provider_tx_id: result.providerTxId,
    payment_page: result.paymentPage,
    provider_response: result.raw,
  }).eq("id", payment.id).select().single();

  if (!result.ok) {
    // deno-lint-ignore no-explicit-any
    const raw = result.raw as any;
    const msg = raw?.message ?? raw?.data?.transactionDescription ?? raw?.error ?? "Le paiement a été refusé par MaishaPay";
    return json({ payment: updated, error: String(msg) }, 402);
  }
  return json({ payment: updated });
}));
