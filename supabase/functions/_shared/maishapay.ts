// Client MaishaPay (API v2 — https://docs.maishapay.net)
// Secrets :
//   MAISHAPAY_PUBLIC_KEY, MAISHAPAY_SECRET_KEY
//   MAISHAPAY_MODE       "0" = sandbox (défaut), "1" = production
//   MAISHAPAY_BASE_URL   défaut https://marchand.maishapay.online/api
//   MAISHAPAY_WEBHOOK_SECRET (optionnel) — vérification HMAC X-MaishaPay-Signature

export type NormalizedStatus = "pending" | "processing" | "success" | "failed" | "cancelled" | "expired";

export type MaishaResult = {
  ok: boolean;
  httpStatus: number;
  status: NormalizedStatus;
  providerTxId?: string;
  paymentPage?: string;
  raw: unknown;
};

function cfg() {
  const publicApiKey = Deno.env.get("MAISHAPAY_PUBLIC_KEY");
  const secretApiKey = Deno.env.get("MAISHAPAY_SECRET_KEY");
  if (!publicApiKey || !secretApiKey) throw new Error("Clés MaishaPay non configurées");
  return {
    base: (Deno.env.get("MAISHAPAY_BASE_URL") ?? "https://marchand.maishapay.online/api").replace(/\/$/, ""),
    gatewayMode: Deno.env.get("MAISHAPAY_MODE") ?? "0",
    publicApiKey,
    secretApiKey,
  };
}

const PROVIDER_NAMES: Record<string, string> = { ORANGE: "Orange Money", AIRTEL: "Airtel Money", MPESA: "M-Pesa", VISA: "Visa", MASTERCARD: "Mastercard" };

/**
 * Explication lisible d'un échec, à partir de la réponse de MaishaPay / de l'opérateur.
 * Ex. Orange Money n'envoie pas de demande USSD quand le solde est insuffisant :
 * on l'indique clairement au membre au lieu d'un « paiement échoué » générique.
 */
// deno-lint-ignore no-explicit-any
export function failureReason(raw: any, provider?: string): string {
  const op = PROVIDER_NAMES[(provider ?? "").toUpperCase()] ?? "Mobile Money";
  const d = raw?.data ?? raw ?? {};
  const text = [raw?.message, d.transactionDescription, d.description, d.message, d.reason, d.statusDescription, raw?.error]
    .filter((v) => typeof v === "string" && v.trim()).join(" · ");
  const t = text.toLowerCase();
  if (/insuffi|balance|solde|not enough|low fund|fonds/.test(t)) {
    return `Solde insuffisant sur votre compte ${op} (pensez aussi aux frais de l'opérateur). Rechargez puis réessayez.`;
  }
  if (/\bpin\b/.test(t)) return `Code PIN ${op} incorrect.`;
  if (/cancel|annul|declined by (the )?(user|customer)|refus/.test(t)) return "Paiement refusé ou annulé sur le téléphone.";
  if (/timeout|time out|expir|délai/.test(t)) return "Délai dépassé : la demande n'a pas été validée à temps.";
  if (/msisdn|subscriber|not registered|unknown (number|wallet)|invalid (number|phone|wallet)|numéro/.test(t)) {
    return `Ce numéro n'est pas un compte ${op} actif.`;
  }
  if (/limit|plafond/.test(t)) return `Plafond de transaction ${op} atteint.`;
  return text ? text.slice(0, 200) : `Le paiement ${op} n'a pas abouti.`;
}

/** Convertit les différents libellés de statut renvoyés par MaishaPay. */
export function normalizeStatus(value: unknown): NormalizedStatus {
  const s = String(value ?? "").toUpperCase();
  if (["SUCCESS", "SUCCESSFUL", "APPROVED", "COMPLETED", "PAID", "200"].includes(s)) return "success";
  if (["FAILED", "FAILURE", "DECLINED", "REJECTED", "ERROR", "400"].includes(s)) return "failed";
  if (["CANCELLED", "CANCELED"].includes(s)) return "cancelled";
  if (s === "EXPIRED") return "expired";
  if (["PROCESSING", "ACCEPTED", "202"].includes(s)) return "processing";
  return "pending";
}

// deno-lint-ignore no-explicit-any
function parse(raw: any, httpStatus: number): MaishaResult {
  const d = raw?.data ?? raw ?? {};
  const statusValue = d.transactionStatus ?? d.payment_status ?? d.status ?? raw?.transactionStatus;
  let status = normalizeStatus(statusValue);
  // "Accepted" / 202 sur l'initiation = en cours chez l'opérateur
  if (status === "pending" && (d.status_code === 202 || httpStatus === 201 || httpStatus === 202)) status = "processing";
  const ok = httpStatus >= 200 && httpStatus < 300 && raw?.status !== "error" && status !== "failed";
  return {
    ok,
    httpStatus,
    status: ok ? status : "failed",
    providerTxId: String(d.transactionId ?? d.transaction_id ?? d.originatingTransactionId ?? "") || undefined,
    paymentPage: d.paymentPage ?? d.payment_url ?? undefined,
    raw,
  };
}

async function post(path: string, body: unknown): Promise<MaishaResult> {
  const c = cfg();
  const res = await fetch(`${c.base}${path}`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Accept: "application/json",
      Authorization: `Bearer ${c.secretApiKey}`,
    },
    body: JSON.stringify(body),
  });
  const text = await res.text();
  let raw: unknown;
  try { raw = JSON.parse(text); } catch { raw = { message: text.slice(0, 1000) }; }
  return parse(raw, res.status);
}

export type Customer = { fullName: string; email?: string | null; phone?: string | null; city?: string | null; address?: string | null };

export function initMobileMoney(p: {
  reference: string; amount: number; currency: string; provider: string; walletId: string;
  callbackUrl: string; customer: Customer;
}) {
  const c = cfg();
  return post("/collect/v2/store/mobileMoney", {
    transactionReference: p.reference,
    gatewayMode: c.gatewayMode,
    publicApiKey: c.publicApiKey,
    secretApiKey: c.secretApiKey,
    order: {
      amount: String(p.amount),
      currency: p.currency,
      customerFullName: p.customer.fullName,
      customerEmailAdress: p.customer.email ?? "",
    },
    paymentChannel: {
      channel: "MOBILEMONEY",
      provider: p.provider, // MPESA | AIRTEL | ORANGE
      walletID: p.walletId, // +243XXXXXXXXX
      callbackUrl: p.callbackUrl,
    },
  });
}

export function initCard(p: {
  reference: string; amount: number; currency: string; provider: string; callbackUrl: string; customer: Customer;
}) {
  const c = cfg();
  const [first, ...rest] = (p.customer.fullName || "Client Goma Cash").split(" ");
  return post("/collect/v3/store/card", {
    transactionReference: p.reference,
    gatewayMode: c.gatewayMode,
    publicApiKey: c.publicApiKey,
    secretApiKey: c.secretApiKey,
    order: {
      amount: String(p.amount),
      currency: p.currency,
      customerFirstname: first,
      customerLastname: rest.join(" ") || first,
      customerAddress: p.customer.address || "Goma",
      customerCity: p.customer.city || "Goma",
      customerPhoneNumber: p.customer.phone ?? "",
      customerEmailAdress: p.customer.email ?? "",
    },
    paymentChannel: {
      channel: "CARD",
      provider: p.provider, // VISA | MASTERCARD
      callbackUrl: p.callbackUrl,
    },
  });
}

/** Vérifie le statut d'une transaction à partir de notre référence. */
export async function checkStatus(reference: string): Promise<MaishaResult> {
  const c = cfg();
  const body = {
    gatewayMode: Number(c.gatewayMode),
    publicApiKey: c.publicApiKey,
    secretApiKey: c.secretApiKey,
    transactionId: reference,
  };
  const r = await post("/transaction/rest/v2/check?useRef=1", body);
  if (r.httpStatus !== 404 && r.httpStatus !== 405) return r;
  // Certains environnements n'acceptent que GET
  const qs = new URLSearchParams({ ...body, gatewayMode: c.gatewayMode, useRef: "1" } as Record<string, string>);
  const res = await fetch(`${c.base}/transaction/rest/v2/check?${qs}`, {
    headers: { Accept: "application/json", Authorization: `Bearer ${c.secretApiKey}` },
  });
  const text = await res.text();
  let raw: unknown;
  try { raw = JSON.parse(text); } catch { raw = { message: text.slice(0, 1000) }; }
  return parse(raw, res.status);
}

export async function verifySignature(payload: string, signature: string | null): Promise<boolean> {
  const secret = Deno.env.get("MAISHAPAY_WEBHOOK_SECRET");
  if (!secret || !signature) return false;
  const key = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"],
  );
  const mac = new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(payload)));
  const expected = "sha256=" + Array.from(mac).map((b) => b.toString(16).padStart(2, "0")).join("");
  if (expected.length !== signature.length) return false;
  let diff = 0;
  for (let i = 0; i < expected.length; i++) diff |= expected.charCodeAt(i) ^ signature.charCodeAt(i);
  return diff === 0;
}
