import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import { checkStatus, NormalizedStatus } from "./maishapay.ts";

/**
 * Met à jour un paiement selon le statut confirmé, et l'applique (crédit du compte
 * ou remboursement du crédit) de manière idempotente si le paiement a réussi.
 */
export async function settlePayment(
  db: SupabaseClient, paymentId: string, status: NormalizedStatus, raw?: unknown,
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
  const { data } = await db.from("payments").update(patch)
    .eq("id", paymentId).is("applied_at", null).select().single();
  return data;
}

/** Interroge MaishaPay puis règle le paiement. */
export async function refreshPayment(db: SupabaseClient, payment: { id: string; reference: string; status: string }) {
  if (!["pending", "processing"].includes(payment.status)) return payment;
  const r = await checkStatus(payment.reference);
  // Une erreur de l'API de vérification ne doit pas marquer le paiement comme échoué
  if (r.httpStatus >= 400 && r.httpStatus !== 404) return payment;
  if (r.status === "pending" || r.status === "processing") {
    return payment.status === r.status ? payment : await settlePayment(db, payment.id, r.status, r.raw);
  }
  return await settlePayment(db, payment.id, r.status, r.raw);
}
