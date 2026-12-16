import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS"
};
function jsonResponse(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed." }, 405);

  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!serviceRoleKey || req.headers.get("authorization") !== `Bearer ${serviceRoleKey}`) {
    return jsonResponse({ error: "Unauthorized." }, 401);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const vapidPublicKey = Deno.env.get("VAPID_PUBLIC_KEY");
  const vapidPrivateKey = Deno.env.get("VAPID_PRIVATE_KEY");
  const vapidSubject = Deno.env.get("VAPID_SUBJECT") || "mailto:hello@connectify.global";
  if (!supabaseUrl || !vapidPublicKey || !vapidPrivateKey) return jsonResponse({ error: "Push delivery is not configured." }, 503);

  let input: Record<string, unknown>;
  try { input = await req.json(); } catch { return jsonResponse({ error: "A valid JSON body is required." }, 400); }
  const userId = String(input.user_id || "");
  const title = String(input.title || "Connectify").slice(0, 80);
  const body = String(input.body || "You have a new update.").slice(0, 220);
  const eventKey = String(input.event_key || crypto.randomUUID()).slice(0, 140) + ":" + userId;
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(userId)) {
    return jsonResponse({ error: "A valid user_id is required." }, 400);
  }

  const siteBase = "https://vibhumsingh1703-pixel.github.io/connectify-website/";
  let targetUrl = siteBase;
  try {
    const candidate = new URL(String(input.url || "./"), siteBase);
    if (candidate.origin === new URL(siteBase).origin && candidate.pathname.startsWith("/connectify-website/")) targetUrl = candidate.href;
  } catch (_) { /* retain safe homepage */ }

  try {
    webpush.setVapidDetails(vapidSubject, vapidPublicKey, vapidPrivateKey);
    const supabase = createClient(supabaseUrl, serviceRoleKey, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data: preferences, error: preferenceError } = await supabase
      .from("notification_preferences").select("push_enabled").eq("user_id", userId).maybeSingle();
    if (preferenceError) throw preferenceError;
    if (!preferences?.push_enabled) {
      await supabase.from("notification_delivery_log").upsert({
        event_key: eventKey, user_id: userId, event_type: "push", channel: "push",
        status: "skipped", provider: "web-push", attempt_count: 0,
        last_error: "Push notifications are disabled for this user."
      }, { onConflict: "event_key,channel" });
      return jsonResponse({ ok: true, sent: 0, skipped: true });
    }

    const { data: subscriptions, error: readError } = await supabase
      .from("connectify_push_subscriptions").select("id, endpoint, p256dh, auth_secret").eq("user_id", userId);
    if (readError) throw readError;

    if (!subscriptions?.length) {
      await supabase.from("notification_delivery_log").upsert({
        event_key: eventKey, user_id: userId, event_type: "push", channel: "push",
        status: "skipped", provider: "web-push", attempt_count: 0,
        last_error: "No active push subscriptions."
      }, { onConflict: "event_key,channel" });
      return jsonResponse({ ok: true, sent: 0, skipped: true });
    }

    const payload = JSON.stringify({ title, body, url: targetUrl, tag: eventKey });
    let sent = 0, failed = 0;
    const errors: string[] = [];
    for (const item of subscriptions) {
      try {
        await webpush.sendNotification({ endpoint: item.endpoint, keys: { p256dh: item.p256dh, auth: item.auth_secret } }, payload, { TTL: 60, urgency: "high" });
        sent++;
      } catch (error) {
        failed++;
        const statusCode = Number((error as { statusCode?: number }).statusCode || 0);
        if (statusCode === 404 || statusCode === 410) await supabase.from("connectify_push_subscriptions").delete().eq("id", item.id);
        errors.push(String((error as Error)?.message || "Push provider error").slice(0, 300));
      }
    }
    await supabase.from("notification_delivery_log").upsert({
      event_key: eventKey, user_id: userId, event_type: "push", channel: "push",
      status: sent > 0 ? "sent" : "failed", provider: "web-push",
      attempt_count: subscriptions.length, last_error: errors.length ? errors.join(" | ").slice(0, 1000) : null,
      sent_at: sent > 0 ? new Date().toISOString() : null
    }, { onConflict: "event_key,channel" });
    return jsonResponse({ ok: true, sent, failed });
  } catch (error) {
    console.error("Connectify push delivery failed:", error);
    return jsonResponse({ error: "Push delivery failed. Check the function logs." }, 500);
  }
});