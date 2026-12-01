// Canaux d'envoi : Push (FCM HTTP v1), E-mail (Gmail SMTP), WhatsApp (OpenWA)
import nodemailer from "npm:nodemailer@6.9.16";
import { normalizePhone } from "./http.ts";

// ---------------------------------------------------------------------
// PUSH — Firebase Cloud Messaging (API HTTP v1)
// Secret : FCM_SERVICE_ACCOUNT = contenu JSON du compte de service Firebase
// ---------------------------------------------------------------------
let cachedToken: { value: string; exp: number } | null = null;

function b64url(input: ArrayBuffer | string): string {
  const bytes = typeof input === "string" ? new TextEncoder().encode(input) : new Uint8Array(input);
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function googleAccessToken(sa: { client_email: string; private_key: string }): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken && cachedToken.exp > now + 60) return cachedToken.value;

  const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64url(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"],
  );
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${claims}`));
  const jwt = `${header}.${claims}.${b64url(sig)}`;

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: jwt }),
  });
  const data = await res.json();
  if (!res.ok) throw new Error(`OAuth Google : ${JSON.stringify(data)}`);
  cachedToken = { value: data.access_token, exp: now + (data.expires_in ?? 3600) };
  return cachedToken.value;
}

export type PushResult = { sent: number; invalidTokens: string[]; errors: string[] };

export async function sendPush(
  tokens: string[], title: string, body: string, data: Record<string, string> = {},
): Promise<PushResult> {
  const raw = Deno.env.get("FCM_SERVICE_ACCOUNT");
  if (!raw) throw new Error("FCM_SERVICE_ACCOUNT non configuré");
  const sa = JSON.parse(raw);
  const accessToken = await googleAccessToken(sa);
  const result: PushResult = { sent: 0, invalidTokens: [], errors: [] };

  await Promise.all(tokens.map(async (token) => {
    const res = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
      method: "POST",
      headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        message: {
          token,
          notification: { title, body },
          data,
          android: { priority: "high", notification: { channel_id: "goma_cash", sound: "default" } },
          apns: { payload: { aps: { sound: "default" } } },
        },
      }),
    });
    if (res.ok) {
      result.sent++;
    } else {
      const txt = await res.text();
      if (res.status === 404 || txt.includes("UNREGISTERED") || txt.includes("INVALID_ARGUMENT")) {
        result.invalidTokens.push(token);
      } else {
        result.errors.push(txt.slice(0, 300));
      }
    }
  }));
  return result;
}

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
  return `<!doctype html><html><body style="margin:0;background:#F4F6F5;font-family:Segoe UI,Helvetica,Arial,sans-serif;color:#14201B">
  <table width="100%" cellpadding="0" cellspacing="0" style="padding:32px 16px"><tr><td align="center">
    <table width="100%" cellpadding="0" cellspacing="0" style="max-width:520px;background:#ffffff;border-radius:16px;overflow:hidden">
      <tr><td style="padding:24px 28px;border-bottom:1px solid #E6EBE8">
        <span style="display:inline-block;width:28px;height:28px;border-radius:8px;background:#0F766E;vertical-align:middle"></span>
        <span style="font-weight:700;font-size:16px;margin-left:8px;vertical-align:middle">${escapeHtml(brand)}</span>
      </td></tr>
      <tr><td style="padding:28px">
        <h1 style="margin:0 0 12px;font-size:20px;line-height:1.3">${escapeHtml(title)}</h1>
        <p style="margin:0;font-size:15px;line-height:1.6;color:#3D4A44">${escapeHtml(body).replace(/\n/g, "<br>")}</p>
      </td></tr>
      <tr><td style="padding:16px 28px 24px;font-size:12px;color:#7A8781">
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
