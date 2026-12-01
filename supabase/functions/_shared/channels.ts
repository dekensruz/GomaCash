// Canaux d'envoi serveur : E-mail (Gmail SMTP) et WhatsApp (OpenWA).
// Les notifications push sont affichées par l'application elle-même (Realtime + tâche de fond),
// à partir de la table `notifications` : aucun service tiers (Firebase) n'est nécessaire.
import nodemailer from "npm:nodemailer@6.9.16";
import { normalizePhone } from "./http.ts";

// ---------------------------------------------------------------------
// E-MAIL — Gmail SMTP (port 465 / SSL ; les ports 25 et 587 sont bloqués sur Supabase)
// Secrets : GMAIL_USER, GMAIL_APP_PASSWORD (mot de passe d'application Google)
// ---------------------------------------------------------------------
let transporter: ReturnType<typeof nodemailer.createTransport> | null = null;

export async function sendEmail(to: string, subject: string, title: string, body: string): Promise<void> {
  const user = Deno.env.get("GMAIL_USER");
  const pass = Deno.env.get("GMAIL_APP_PASSWORD");
  if (!user || !pass) throw new Error("GMAIL_USER / GMAIL_APP_PASSWORD non configurés");
  transporter ??= nodemailer.createTransport({
    host: "smtp.gmail.com",
    port: 465,
    secure: true,
    auth: { user, pass },
  });
  const fromName = Deno.env.get("MAIL_FROM_NAME") ?? "Goma Cash";
  await transporter.sendMail({
    from: `"${fromName}" <${user}>`,
    to,
    subject,
    text: `${title}\n\n${body}\n\n— ${fromName}`,
    html: emailTemplate(title, body, fromName),
  });
}

function escapeHtml(s: string) {
  return s.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]!));
}

function emailTemplate(title: string, body: string, brand: string): string {
  return `<!doctype html><html><body style="margin:0;background:#F6F9FC;font-family:Segoe UI,Helvetica,Arial,sans-serif;color:#0A2540">
  <table width="100%" cellpadding="0" cellspacing="0" style="padding:32px 16px"><tr><td align="center">
    <table width="100%" cellpadding="0" cellspacing="0" style="max-width:520px;background:#ffffff;border-radius:16px;overflow:hidden">
      <tr><td style="padding:24px 28px;border-bottom:1px solid #E6EBF1">
        <span style="display:inline-block;width:28px;height:28px;border-radius:8px;background:#635BFF;vertical-align:middle"></span>
        <span style="font-weight:700;font-size:16px;margin-left:8px;vertical-align:middle">${escapeHtml(brand)}</span>
      </td></tr>
      <tr><td style="padding:28px">
        <h1 style="margin:0 0 12px;font-size:20px;line-height:1.3">${escapeHtml(title)}</h1>
        <p style="margin:0;font-size:15px;line-height:1.6;color:#425466">${escapeHtml(body).replace(/\n/g, "<br>")}</p>
      </td></tr>
      <tr><td style="padding:16px 28px 24px;font-size:12px;color:#8792A2">
        Ce message vous est envoyé automatiquement par ${escapeHtml(brand)}. Vous pouvez gérer vos préférences de notification dans l'application.
      </td></tr>
    </table>
  </td></tr></table></body></html>`;
}

// ---------------------------------------------------------------------
// WHATSAPP — OpenWA (auto-hébergé)
// Secrets : OPENWA_URL (ex. https://wa.mondomaine.com), OPENWA_API_KEY, OPENWA_SESSION_ID
// ---------------------------------------------------------------------
export async function sendWhatsApp(phone: string, text: string): Promise<void> {
  const base = Deno.env.get("OPENWA_URL");
  const key = Deno.env.get("OPENWA_API_KEY");
  const session = Deno.env.get("OPENWA_SESSION_ID");
  if (!base || !key || !session) throw new Error("OPENWA_URL / OPENWA_API_KEY / OPENWA_SESSION_ID non configurés");
  const number = normalizePhone(phone);
  if (!number) throw new Error(`Numéro WhatsApp invalide : ${phone}`);

  const res = await fetch(`${base.replace(/\/$/, "")}/api/sessions/${encodeURIComponent(session)}/messages/send-text`, {
    method: "POST",
    headers: { "Content-Type": "application/json", "X-API-Key": key },
    body: JSON.stringify({ chatId: `${number}@c.us`, text: text.slice(0, 4096), linkPreview: false }),
  });
  if (!res.ok) throw new Error(`OpenWA ${res.status} : ${(await res.text()).slice(0, 300)}`);
}
