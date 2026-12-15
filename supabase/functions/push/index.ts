// Delivers one notification to every phone and browser of the person it is for.
// The database calls this for each new row in public.notifications
// (see private.send_push in supabase/schema.sql); it is not called by the app.
//
// Secrets (Supabase Dashboard -> Edge Functions -> Secrets):
//   PUSH_SECRET          shared with private.settings.push_secret
//   FCM_SERVICE_ACCOUNT  Firebase service account JSON (Android)
//   VAPID_KEYS           {"publicKey": JWK, "privateKey": JWK} (browsers, iPhone home-screen app)
// Deploy: supabase functions deploy push --no-verify-jwt
import * as webpush from "jsr:@negrel/webpush@0.5.0";

type Target = {
  token: string;
  platform: "android" | "web";
  subscription: webpush.PushSubscription | null;
};

type Notification = {
  id: string;
  note_id: string;
  kind: string;
  title: string;
  body: string;
  badge: number;
  targets: Target[];
};

const env = (name: string) => Deno.env.get(name) ?? "";
const pushSecret = env("PUSH_SECRET");
const serviceAccount = env("FCM_SERVICE_ACCOUNT") ? JSON.parse(env("FCM_SERVICE_ACCOUNT")) : null;
const vapidKeys = env("VAPID_KEYS")
  ? await webpush.importVapidKeys(JSON.parse(env("VAPID_KEYS")))
  : null;

// Push services contact this address if something is wrong with our messages.
const contact = "https://mpoufi21.github.io/note_making/";

Deno.serve(async (req) => {
  if (!pushSecret || req.headers.get("x-push-secret") !== pushSecret) {
    return new Response("Forbidden", { status: 403 });
  }
  const n: Notification = await req.json();
  const web = vapidKeys
    ? await webpush.ApplicationServer.new({ contactInformation: contact, vapidKeys })
    : null;

  // Tokens the push service says no longer exist (app uninstalled, permission revoked).
  const gone: string[] = [];
  await Promise.all(
    n.targets.map(async (t) => {
      try {
        const delivered = t.platform === "android"
          ? await sendAndroid(t.token, n)
          : await sendWeb(web, t.subscription!, n);
        if (!delivered) gone.push(t.token);
      } catch (e) {
        console.error(`push to ${t.platform} failed:`, String(e));
      }
    }),
  );
  if (gone.length > 0) await forget(gone);
  return Response.json({ targets: n.targets.length, gone: gone.length });
});

// ------------------------------------------------------------ Android (FCM)

async function sendAndroid(token: string, n: Notification): Promise<boolean> {
  if (!serviceAccount) throw new Error("FCM_SERVICE_ACCOUNT is not set");
  const res = await fetch(
    `https://fcm.googleapis.com/v1/projects/${serviceAccount.project_id}/messages:send`,
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${await googleAccessToken()}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        message: {
          token,
          notification: { title: n.title, body: n.body },
          data: { note_id: n.note_id, kind: n.kind },
          // Icon and colour come from the app's AndroidManifest.xml.
          android: { priority: "high", notification: { notification_count: n.badge } },
        },
      }),
    },
  );
  if (res.ok) return true;
  const error = await res.text();
  if (res.status === 404 || error.includes("UNREGISTERED") || error.includes("registration token")) {
    return false;
  }
  throw new Error(`FCM ${res.status}: ${error}`);
}

let cachedToken: { value: string; expires: number } | null = null;

/** OAuth token for the FCM API, signed with the service account's key. */
async function googleAccessToken(): Promise<string> {
  if (cachedToken && cachedToken.expires > Date.now() + 60_000) return cachedToken.value;
  const now = Math.floor(Date.now() / 1000);
  const claims = {
    iss: serviceAccount.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  };
  const unsigned = `${b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }))}.${b64url(JSON.stringify(claims))}`;
  const pem = (serviceAccount.private_key as string).replace(/-----[^-]+-----|\s/g, "");
  const key = await crypto.subtle.importKey(
    "pkcs8",
    Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsigned),
  );
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${unsigned}.${b64url(signature)}`,
    }),
  });
  if (!res.ok) throw new Error(`Google OAuth ${res.status}: ${await res.text()}`);
  const { access_token, expires_in } = await res.json();
  cachedToken = { value: access_token, expires: Date.now() + expires_in * 1000 };
  return access_token;
}

function b64url(data: string | ArrayBuffer): string {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : new Uint8Array(data);
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

// ------------------------------------------- browsers and iPhone (Web Push)

async function sendWeb(
  server: webpush.ApplicationServer | null,
  subscription: webpush.PushSubscription,
  n: Notification,
): Promise<boolean> {
  if (!server) throw new Error("VAPID_KEYS is not set");
  try {
    // Read by web/sw.js.
    const payload = { id: n.id, title: n.title, body: n.body, note_id: n.note_id, badge: n.badge };
    await server.subscribe(subscription).pushTextMessage(JSON.stringify(payload), {
      urgency: webpush.Urgency.High,
      ttl: 2 * 24 * 3600,
    });
    return true;
  } catch (e) {
    if (e instanceof webpush.PushMessageError) {
      if (e.response.status === 404 || e.response.status === 410) return false;
      throw new Error(`Web Push ${e.response.status}: ${await e.response.text()}`);
    }
    throw e;
  }
}

// ---------------------------------------------------------------- cleanup

async function forget(tokens: string[]) {
  const url = env("SUPABASE_URL");
  const key = env("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) return;
  const list = tokens.map((t) => `"${t.replace(/["\\]/g, "\\$&")}"`).join(",");
  const res = await fetch(`${url}/rest/v1/push_tokens?token=in.(${encodeURIComponent(list)})`, {
    method: "DELETE",
    headers: { apikey: key, Authorization: `Bearer ${key}` },
  });
  if (!res.ok) console.error("could not forget tokens:", res.status, await res.text());
}
