// Déclenchée par la base (trigger pg_net) à chaque nouvelle notification.
// Envoie l'e-mail et le message WhatsApp en respectant les préférences de l'utilisateur.
import { adminClient, env, error, handle, json } from "../_shared/http.ts";
import { sendEmail, sendWhatsApp } from "../_shared/channels.ts";

Deno.serve(handle(async (req) => {
  if (req.headers.get("x-webhook-secret") !== env("NOTIFY_WEBHOOK_SECRET")) {
    return error("Non autorisé", 401);
  }
  const { notification_id } = await req.json();
  const db = adminClient();

  const { data: n } = await db.from("notifications").select("*").eq("id", notification_id).single();
  if (!n) return error("Notification introuvable", 404);

  const { data: p } = await db.from("profiles").select("*").eq("id", n.user_id).single();
  if (!p) return error("Profil introuvable", 404);

  const channels: string[] = n.channels ?? [];
  const update: Record<string, string> = {};

  const tasks: Promise<void>[] = [];

  // PUSH : affichée par l'application (Realtime / tâche de fond), rien à envoyer ici
  if (channels.includes("push")) update.push_status = p.notify_push ? "in_app" : "disabled";

  // E-MAIL
  if (channels.includes("email")) {
    tasks.push((async () => {
      if (!p.notify_email) { update.email_status = "disabled"; return; }
      if (!p.email) { update.email_status = "no_email"; return; }
      try {
        await sendEmail(p.email, n.title, n.title, n.body);
        update.email_status = "sent";
      } catch (e) {
        update.email_status = `failed: ${(e as Error).message}`.slice(0, 500);
      }
    })());
  }

  // WHATSAPP
  if (channels.includes("whatsapp")) {
    tasks.push((async () => {
      if (!p.notify_whatsapp) { update.whatsapp_status = "disabled"; return; }
      if (!p.phone) { update.whatsapp_status = "no_phone"; return; }
      try {
        await sendWhatsApp(p.phone, `*${n.title}*\n\n${n.body}\n\n_Goma Cash_`);
        update.whatsapp_status = "sent";
      } catch (e) {
        update.whatsapp_status = `failed: ${(e as Error).message}`.slice(0, 500);
      }
    })());
  }

  await Promise.all(tasks);
  if (Object.keys(update).length) await db.from("notifications").update(update).eq("id", n.id);
  return json({ ok: true, ...update });
}));
