// URL de rappel MaishaPay (Mobile Money : POST JSON ; Carte : redirection GET avec paramètres).
// Le statut n'est jamais cru sur parole : il est re-vérifié via l'API (ou par signature HMAC).
import { adminClient, json } from "../_shared/http.ts";
import { normalizeStatus, verifySignature } from "../_shared/maishapay.ts";
import { refreshPayment, settlePayment } from "../_shared/payments.ts";

Deno.serve(async (req) => {
  const url = new URL(req.url);
  const rawBody = req.method === "POST" ? await req.text() : "";
  // deno-lint-ignore no-explicit-any
  let payload: any = {};
  try { payload = rawBody ? JSON.parse(rawBody) : {}; } catch { payload = Object.fromEntries(new URLSearchParams(rawBody)); }
  const q = Object.fromEntries(url.searchParams);
  const d = payload?.data ?? payload;

  const reference = q.transactionRefId ?? d.transactionRefId ?? d.originatingTransactionId ??
    d.transactionReference ?? d.reference ?? q.reference;

  let finalStatus = "pending";
  if (reference) {
    const db = adminClient();
    const { data: payment } = await db.from("payments").select("*").eq("reference", reference).maybeSingle();
    if (payment) {
      try {
        const signed = await verifySignature(rawBody, req.headers.get("x-maishapay-signature"));
        if (signed) {
          const st = normalizeStatus(d.payment_status ?? d.transactionStatus ?? d.status);
          if (st !== "pending" && st !== "processing") await settlePayment(db, payment.id, st, payload, payment.provider);
        } else {
          await refreshPayment(db, payment);
        }
      } catch (e) {
        console.error("callback:", (e as Error).message);
      }
      const { data: fresh } = await db.from("payments").select("status").eq("id", payment.id).single();
      finalStatus = fresh?.status ?? "pending";
    }
  }

  // Retour navigateur après paiement par carte
  if (req.method === "GET") {
    const ret = Deno.env.get("APP_RETURN_URL");
    if (ret) {
      const target = new URL(ret);
      target.searchParams.set("status", finalStatus);
      if (reference) target.searchParams.set("reference", reference);
      return Response.redirect(target.toString(), 302);
    }
    const msg = finalStatus === "success"
      ? "Paiement confirmé. Vous pouvez retourner dans l'application Goma Cash."
      : "Paiement en cours de vérification. Retournez dans l'application Goma Cash pour suivre son statut.";
    return new Response(msg, { headers: { "Content-Type": "text/plain; charset=utf-8" } });
  }
  return json({ received: true, status: finalStatus });
});
