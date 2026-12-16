// Translates one note (title and text) or one comment into Greek, English or Italian
// for the classmate who asked. Called by the app (Repo.translate). Nothing is stored.
//
// Takes a note or comment id, never free text: it reads the text itself with the
// caller's login, so the database's security rules decide what can be translated,
// and the free quota can't be used to translate anything else.
//
// Secrets (Supabase Dashboard -> Edge Functions -> Secrets):
//   AZURE_TRANSLATOR_KEY     KEY 1 of the Azure Translator resource (free tier F0)
//   AZURE_TRANSLATOR_REGION  that resource's Location/Region, e.g. francecentral
// Deploy: supabase functions deploy translate   (keep JWT verification on)
import { withSupabase } from "npm:@supabase/server@1.10.0";

const languages = ["el", "en", "it"];
const env = (name: string) => Deno.env.get(name) ?? "";
const azureKey = env("AZURE_TRANSLATOR_KEY");
const azureRegion = env("AZURE_TRANSLATOR_REGION");
// The Europe endpoint processes text in France Central or West Europe.
const azureUrl = "https://api-eur.cognitive.microsofttranslator.com/translate?api-version=3.0";
const maxChars = 50_000; // Azure's limit per request.

type AzureResult = {
  detectedLanguage?: { language: string };
  translations: { text: string }[];
};

/** The app opens Google Translate instead. */
const fallback = (reason: "quota" | "unavailable") => Response.json({ status: "fallback", reason });

Deno.serve(
  withSupabase({ auth: "user" }, async (req, ctx) => {
    const { kind, id, to } = await req.json().catch(() => ({}));
    if (!["note", "comment"].includes(kind) || typeof id !== "string" || !languages.includes(to)) {
      return Response.json({ error: "bad_request" }, { status: 400 });
    }

    const { data: row, error } = await ctx.supabase
      .from(kind === "note" ? "notes" : "comments")
      .select(kind === "note" ? "title, body" : "body")
      .eq("id", id)
      .maybeSingle<{ title?: string; body: string }>();
    if (error) {
      console.error(`reading ${kind} failed:`, error.message);
      return Response.json({ error: "read_failed" }, { status: 500 });
    }
    if (!row) return Response.json({ error: "not_found" }, { status: 404 });

    // Same order as the app expects: [title, body] for a note, [body] for a comment.
    const texts: string[] = kind === "note" ? [row.title ?? "", row.body ?? ""] : [row.body ?? ""];
    const filled = texts.map((t, i) => ({ t, i })).filter(({ t }) => t.trim() !== "");
    if (filled.length === 0) return Response.json({ error: "empty" }, { status: 400 });
    if (filled.reduce((n, { t }) => n + t.length, 0) > maxChars) return fallback("unavailable");
    if (!azureKey || !azureRegion) {
      console.error("AZURE_TRANSLATOR_KEY or AZURE_TRANSLATOR_REGION is not set");
      return fallback("unavailable");
    }

    let res: Response;
    try {
      res = await fetch(`${azureUrl}&to=${to}`, {
        method: "POST",
        headers: {
          "Ocp-Apim-Subscription-Key": azureKey,
          "Ocp-Apim-Subscription-Region": azureRegion,
          "Content-Type": "application/json",
        },
        body: JSON.stringify(filled.map(({ t }) => ({ Text: t }))),
        signal: AbortSignal.timeout(10_000),
      });
    } catch (e) {
      console.error("Azure did not answer:", String(e));
      return fallback("unavailable");
    }
    if (!res.ok) {
      const body = await res.text();
      // 403001: the free tier's monthly quota is used up.
      if (body.includes("403001")) return fallback("quota");
      console.error(`Azure ${res.status}:`, body);
      return fallback("unavailable");
    }

    const results: AzureResult[] = await res.json();
    // The longest text (usually the body) gives the most reliable language guess.
    let longest = 0;
    filled.forEach(({ t }, k) => {
      if (t.length > filled[longest].t.length) longest = k;
    });
    const from = results[longest].detectedLanguage?.language ?? "";
    if (from === to) return Response.json({ status: "same", from });

    const out = [...texts];
    filled.forEach(({ i }, k) => (out[i] = results[k].translations[0].text));
    return Response.json({ status: "ok", from, texts: out });
  }),
);
