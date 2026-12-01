// Inscription d'un membre au guichet par un agent (le membre n'a pas forcément de smartphone).
// Corps : { full_name, phone, email?, password?, address?, occupation?, id_number?, activate?: boolean }
import { adminClient, handle, HttpError, json, normalizePhone, requireUser } from "../_shared/http.ts";

Deno.serve(handle(async (req) => {
  const { profile, client } = await requireUser(req);
  if (!["agent", "admin"].includes(profile.role)) throw new HttpError("Réservé au personnel", 403);

  const b = await req.json();
  const phone = normalizePhone(b.phone);
  if (!b.full_name || !phone) throw new HttpError("Nom complet et téléphone obligatoires");

  const email = (b.email as string | undefined)?.trim() || `${phone}@membres.gomacash.local`;
  const password = (b.password as string | undefined) || crypto.randomUUID().slice(0, 12);

  const db = adminClient();
  const { data: created, error } = await db.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
    user_metadata: { full_name: b.full_name, phone: `+${phone}`, created_by_staff: true },
  });
  if (error) throw new HttpError(error.message);

  const id = created.user.id;
  await db.from("profiles").update({
    full_name: b.full_name,
    phone: `+${phone}`,
    email: b.email ? email : null,
    address: b.address ?? null,
    occupation: b.occupation ?? null,
    id_number: b.id_number ?? null,
  }).eq("id", id);

  if (b.activate !== false) {
    // Exécuté avec le jeton de l'agent pour passer le contrôle de rôle SQL
    const { error: e2 } = await client.rpc("activate_member", { p_member: id });
    if (e2) throw new HttpError(e2.message);
  }

  return json({ id, email, temporary_password: b.password ? undefined : password });
}));
