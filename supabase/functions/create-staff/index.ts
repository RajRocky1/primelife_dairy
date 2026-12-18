import { createClient } from "npm:@supabase/supabase-js@2";

function json(body: Record<string, unknown>, status = 200) {
  return Response.json(body, {
    status,
    headers: { "Cache-Control": "no-store" },
  });
}

function envKey(legacy: string, modern: string): string {
  const old = Deno.env.get(legacy);
  if (old) return old;
  const keys = JSON.parse(Deno.env.get(modern) ?? "{}");
  return typeof keys.default === "string" ? keys.default : "";
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  try {
    const auth = req.headers.get("Authorization") ?? "";
    const token = /^Bearer ([^\s]+)$/i.exec(auth)?.[1];
    if (!token) return json({ error: "Authentication required" }, 401);

    const url = Deno.env.get("SUPABASE_URL");
    const publicKey = envKey("SUPABASE_ANON_KEY", "SUPABASE_PUBLISHABLE_KEYS");
    const serviceKey = envKey("SUPABASE_SERVICE_ROLE_KEY", "SUPABASE_SECRET_KEYS");
    if (!url || !publicKey || !serviceKey) {
      return json({ error: "Server configuration unavailable" }, 503);
    }

    const scoped = createClient(url, publicKey, {
      global: { headers: { Authorization: `Bearer ${token}` } },
      auth: { persistSession: false, autoRefreshToken: false },
    });

    // Validate the JWT against Auth, then check the database's owner+AAL2 rule.
    const { data: { user }, error: authError } = await scoped.auth.getUser(token);
    if (authError || !user) return json({ error: "Authentication required" }, 401);

    const { data: authorized, error: authorizationError } =
      await scoped.rpc("owner_can_manage_staff");
    if (authorizationError || authorized !== true) {
      return json({ error: "Verified owner access required" }, 403);
    }

    let body: Record<string, unknown>;
    try {
      const raw = await req.text();
      if (raw.length > 16000) return json({ error: "Invalid request" }, 400);
      const parsed = JSON.parse(raw);
      if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
        return json({ error: "Invalid request" }, 400);
      }
      body = parsed;
    } catch {
      return json({ error: "Invalid request" }, 400);
    }

    const fullName = typeof body.full_name === "string" ? body.full_name.trim() : "";
    const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
    const password = typeof body.password === "string" ? body.password : "";
    const permissions = body.permissions;
    if (
      !fullName || fullName.length > 120 ||
      !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 254 ||
      password.length < 12 || new TextEncoder().encode(password).length > 72 ||
      !Array.isArray(permissions) || permissions.length > 100 ||
      !permissions.every((code) => typeof code === "string" && code.length <= 100) ||
      new Set(permissions).size !== permissions.length
    ) {
      return json({ error: "Invalid staff details" }, 400);
    }

    // Verify all requested codes before invoking the privileged Auth API.
    const { data: catalog, error: catalogError } = await scoped
      .from("permission_catalog").select("code");
    if (catalogError || !catalog) return json({ error: "Access verification failed" }, 403);
    const allowedCodes = new Set(catalog.map((row) => row.code));
    if (!permissions.every((code) => allowedCodes.has(code))) {
      return json({ error: "Invalid permissions" }, 400);
    }

    // Privileged client is server-only, created only after owner authorization.
    const admin = createClient(url, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const { data, error } = await admin.auth.admin.createUser({
      email,
      password,
      // The owner must confirm the staff member controls this address.
      email_confirm: true,
      app_metadata: {
        primelife_staff_provisioning: {
          owner_id: user.id,
          full_name: fullName,
          permissions,
        },
      },
    });

    if (error || !data.user) {
      if (error?.code === "email_exists" || error?.code === "user_already_exists") {
        return json({ error: "Email already registered" }, 409);
      }
      if (error?.code === "weak_password" || error?.code === "validation_failed") {
        return json({ error: "Invalid staff details" }, 400);
      }
      return json({ error: "Account creation could not be confirmed" }, 500);
    }

    // Do not report success unless the staff profile was provisioned.
    const { data: profile, error: profileError } = await scoped
      .from("user_profiles").select("user_id, role, is_active")
      .eq("user_id", data.user.id).eq("role", "staff").maybeSingle();
    if (profileError || !profile || !profile.is_active) {
      return json({ error: "Account creation could not be confirmed" }, 500);
    }

    // Never return passwords, access tokens, or the admin API response.
    return json({ ok: true, user_id: data.user.id }, 201);
  } catch {
    // Do not log or return the body, headers, keys, or password.
    return json({ error: "Unable to create staff account" }, 500);
  }
});
