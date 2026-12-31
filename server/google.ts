// Supabase Edge Function "google" (JWT check off: Google sends the player's browser here).
// Turns Google's one-time code into the player's Google account number and leaves it for the game
// server, under the hash of the random `state` that the phone made. Nothing else is stored.
// Secrets: GOOGLE_CLIENT_SECRET. The client id is public and also in scripts/net/net.gd.
const CLIENT_ID = "273258926226-qolrejq14rlruesaa3tnb54u5h4ojns1.apps.googleusercontent.com";
const base = Deno.env.get("SUPABASE_URL")!;
const key = Object.values(JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS")!))[0] as string;

const say = (text: string, status = 200) =>
  new Response(text, { status, headers: { "Content-Type": "text/plain; charset=utf-8" } });

Deno.serve(async (req) => {
  const q = new URL(req.url).searchParams;
  const state = q.get("state") ?? "";
  if (!/^[0-9a-f]{64}$/.test(state)) return say("Please start the sign-in from the game.", 400);
  const code = q.get("code");
  if (!code) return say("You are not signed in. Go back to Ashta Chamma and try again.");
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    body: new URLSearchParams({
      code,
      client_id: CLIENT_ID,
      client_secret: Deno.env.get("GOOGLE_CLIENT_SECRET")!,
      redirect_uri: `${base}/functions/v1/google`,
      grant_type: "authorization_code",
    }),
  });
  if (!res.ok) {
    console.error("google refused the code", res.status);
    return say("Google sign-in did not work. Go back to Ashta Chamma and try again.", 502);
  }
  // The token comes straight from Google over TLS, so its signature needs no check.
  const part = (await res.json()).id_token.split(".")[1].replace(/-/g, "+").replace(/_/g, "/");
  const sub: string = JSON.parse(atob(part)).sub;
  const hash = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(state)));
  const headers = { apikey: key, "Content-Type": "application/json" };
  const old = new Date(Date.now() - 3600_000).toISOString();
  await fetch(`${base}/rest/v1/logins?created_at=lt.${old}`, { method: "DELETE", headers });
  const saved = await fetch(`${base}/rest/v1/logins`, {
    method: "POST",
    headers,
    body: JSON.stringify({
      state_hash: Array.from(hash, (b) => b.toString(16).padStart(2, "0")).join(""),
      google_id: sub,
    }),
  });
  if (!saved.ok) {
    console.error("could not save the login", saved.status);
    return say("Something went wrong. Go back to Ashta Chamma and try again.", 502);
  }
  return say("You are signed in. Go back to Ashta Chamma.");
});
