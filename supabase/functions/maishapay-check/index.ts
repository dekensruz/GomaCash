// Vérifie le statut d'un paiement auprès de MaishaPay (appelé par l'app en attente de confirmation).
// Corps : { payment_id }
import { adminClient, handle, HttpError, json, requireUser } from "../_shared/http.ts";
import { refreshPayment } from "../_shared/payments.ts";

Deno.serve(handle(async (req) => {
  const { profile } = await requireUser(req);
  const { payment_id } = await req.json();
  const db = adminClient();
  const { data: payment } = await db.from("payments").select("*").eq("id", payment_id).single();
  if (!payment) throw new HttpError("Paiement introuvable", 404);
  const isStaff = profile.role === "agent" || profile.role === "admin";
  if (payment.member_id !== profile.id && !isStaff) throw new HttpError("Accès refusé", 403);

  await refreshPayment(db, payment);
  const { data: fresh } = await db.from("payments").select("*").eq("id", payment_id).single();
  return json({ payment: fresh });
}));
