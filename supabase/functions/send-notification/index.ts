// Déclenchée par la base (trigger pg_net) à chaque nouvelle notification.
// Envoie le message sur les canaux demandés en respectant les préférences du membre.
import { adminClient, env, error, handle, json } from "../_shared/http.ts";
import { sendEmail, sendPush, sendWhatsApp } from "../_shared/channels.ts";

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

  // PUSH
  if (channels.includes("push")) {
    tasks.push((async () => {
      if (!p.notify_push) { update.push_status = "disabled"; return; }
      const { data: tokens } = await db.from("device_tokens").select("token").eq("user_id", p.id);
      const list = (tokens ?? []).map((t) => t.token as string);
      if (!list.length) { update.push_status = "no_device"; return; }
      try {
        const data: Record<string, string> = { notification_id: n.id, type: n.type };
        for (const [k, v] of Object.entries(n.data ?? {})) data[k] = String(v);
        const r = await sendPush(list, n.title, n.body, data);
        if (r.invalidTokens.length) await db.from("device_tokens").delete().in("token", r.invalidTokens);
        update.push_status = r.sent > 0 ? "sent" : `failed: ${r.errors[0] ?? "jeton invalide"}`;
      } catch (e) {
        update.push_status = `failed: ${(e as Error).message}`.slice(0, 500);
      }
    })());
  }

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
