import { createClient } from 'npm:@supabase/supabase-js@2';

// Deploy only on the server. No service-role key belongs in the Flutter build.
Deno.serve(async (request) => {
  const json = (status: number, body: object) => new Response(JSON.stringify(body), {
    status, headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
  });
  if (request.method !== 'POST') return json(405, { error: 'method_not_allowed' });
  const bearer = request.headers.get('Authorization') ?? '';
  if (!bearer.startsWith('Bearer ')) return json(401, { error: 'unauthorized' });
  const url = Deno.env.get('SUPABASE_URL');
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !serviceKey) return json(503, { error: 'service_unavailable' });
  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  try {
    // The target ID is derived only from the verified caller, never request JSON.
    const { data, error } = await admin.auth.getUser(bearer.substring(7));
    if (error || !data.user) return json(401, { error: 'unauthorized' });
    const input = await request.text();
    if (input.length > 16384) return json(413, { error: 'request_too_large' });
    let body: Record<string, unknown>;
    try { body = input.length ? JSON.parse(input) : {}; } catch { return json(400, { error: 'invalid_input' }); }
    if (body === null || typeof body !== 'object' || Array.isArray(body)) return json(400, { error: 'invalid_input' });
    const appleLinked = data.user.identities?.some((identity) => identity.provider === 'apple');
    if (appleLinked) {
      const token = body.apple_refresh_token;
      const clientId = Deno.env.get('APPLE_SERVICE_ID');
      const clientSecret = Deno.env.get('APPLE_CLIENT_SECRET');
      if (typeof token !== 'string' || !token) return json(409, { error: 'apple_reauthentication_required' });
      if (!clientId || !clientSecret) return json(503, { error: 'apple_revocation_not_configured' });
      const revoked = await fetch('https://appleid.apple.com/auth/revoke', {
        method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
        body: new URLSearchParams({ client_id: clientId, client_secret: clientSecret,
          token, token_type_hint: 'refresh_token' }), signal: AbortSignal.timeout(10000),
      });
      if (!revoked.ok) return json(502, { error: 'apple_revocation_failed' });
    }
    const deleted = await admin.auth.admin.deleteUser(data.user.id);
    if (deleted.error) return json(500, { error: 'delete_failed' });
    return json(200, { deleted: true });
  } catch {
    // Never echo provider tokens or SDK exceptions into responses or logs.
    return json(503, { error: 'service_unavailable' });
  }
});
