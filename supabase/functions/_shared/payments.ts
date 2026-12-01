import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import { checkStatus, failureReason, NormalizedStatus } from "./maishapay.ts";

/** Sans confirmation de l'opérateur après ce délai, le paiement est considéré comme expiré. */
const PENDING_TIMEOUT_MS = 10 * 60 * 1000;

type PaymentRow = { id: string; reference: string; status: string; provider?: string; created_at?: string };

/**
 * Met à jour un paiement selon le statut confirmé, et l'applique (crédit du compte
 * ou remboursement du crédit) de manière idempotente si le paiement a réussi.
 * Un paiement expiré qui finit par réussir (rappel tardif) est quand même appliqué.
 */
export async function settlePayment(
  db: SupabaseClient, paymentId: string, status: NormalizedStatus, raw?: unknown, provider?: string, reason?: string,
) {
  if (status === "success") {
    const { data, error } = await db.rpc("apply_payment", { p_payment: paymentId });
    if (error) {
      await db.from("payments").update({ provider_response: { apply_error: error.message, raw } }).eq("id", paymentId);
      throw new Error(error.message);
    }
    return data;
  }
  const patch: Record<string, unknown> = { status };
  if (raw !== undefined) patch.provider_response = raw;
  if (["failed", "cancelled", "expired"].includes(status)) patch.failure_reason = reason ?? failureReason(raw, provider);
  const { data } = await db.from("payments").update(patch)
    .eq("id", paymentId).is("applied_at", null).select().single();
  return data;
}

/** Interroge MaishaPay puis règle le paiement. */
export async function refreshPayment(db: SupabaseClient, payment: PaymentRow) {
  if (!["pending", "processing"].includes(payment.status)) return payment;
  const r = await checkStatus(payment.reference);
  const age = payment.created_at ? Date.now() - new Date(payment.created_at).getTime() : 0;

  // Une erreur de l'API de vérification ne doit pas marquer le paiement comme échoué
  if (r.httpStatus >= 400 && r.httpStatus !== 404) return payment;

  if (r.status === "pending" || r.status === "processing") {
    if (age > PENDING_TIMEOUT_MS) {
      return await settlePayment(db, payment.id, "expired", r.raw, payment.provider,
        "Aucune confirmation reçue. Si la demande n'est pas apparue sur votre téléphone, " +
          "vérifiez votre solde (l'opérateur n'envoie rien quand il est insuffisant) puis réessayez.");
    }
    return payment.status === r.status ? payment : await settlePayment(db, payment.id, r.status, r.raw, payment.provider);
  }
  return await settlePayment(db, payment.id, r.status, r.raw, payment.provider);
}
