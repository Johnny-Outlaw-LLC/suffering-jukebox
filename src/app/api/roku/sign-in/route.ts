import { createHmac, randomInt, randomUUID, timingSafeEqual } from "node:crypto";
import { NextRequest, NextResponse } from "next/server";
import { newCarKey } from "@/lib/carplay-library";
import { clientIp, rateLimited } from "@/lib/jukebox-request";
import { createSjAuthClient, createSjServiceClient, JUKEBOX_SCHEMA } from "@/lib/sj-admin-auth";

const MINUTE = 60_000;
const HOUR = 60 * MINUTE;
const CODE_VALIDITY = 15 * MINUTE;
const CODE_LENGTH = 4;
const MAX_CODE_ATTEMPTS = 3;
const MAX_DAILY_ATTEMPTS = 10;

type Service = ReturnType<typeof createSjServiceClient>;

const since = (ms: number) => new Date(Date.now() - ms).toISOString();
const attempts = (db: Service) => db.schema(JUKEBOX_SCHEMA).from("roku_email_attempts");
const reply = (status: string, fields: object = {}) => NextResponse.json({ status, ...fields }, {
  headers: { "Cache-Control": "private, no-store" },
});

async function emailExists(db: Service, email: string) {
  // Shutterfield and Suffering Jukebox use the same Supabase Auth project.
  const { data, error } = await db.schema("sf").rpc("tv_account_exists", { p_email: email });
  if (error) throw error;
  return data === true;
}

async function countSince(db: Service, column: "email" | "ip", value: string, kind: string, ms: number) {
  const { count, error } = await attempts(db).select("id", { count: "exact", head: true })
    .eq(column, value).eq("kind", kind).gte("created_at", since(ms));
  if (error) throw error;
  return count ?? 0;
}

function codeHash(id: string, code: string) {
  const secret = process.env.SUPABASE_SERVICE_ROLE_KEY?.trim();
  if (!secret) throw new Error("Missing code secret");
  return createHmac("sha256", secret).update(`roku-email:${id}:${code}`).digest("hex");
}

async function issueKey(db: Service, userId: string) {
  const key = newCarKey();
  const { error } = await db.schema(JUKEBOX_SCHEMA).from("carplay_keys")
    .insert({ user_id: userId, token_hash: key.hash, device_id: `roku-${randomUUID()}` });
  if (error) throw error;
  return reply("approved", { key: key.raw });
}

async function sendCode(db: Service, email: string, ip: string) {
  const [emailCount, ipCount] = await Promise.all([
    countSince(db, "email", email, "code", HOUR), countSince(db, "ip", ip, "code", HOUR),
  ]);
  if (emailCount >= 5 || ipCount >= 20) return reply("slow_down");
  // Give the same response for unknown addresses, without creating an account.
  if (!await emailExists(db, email)) return reply("sent", { code_length: CODE_LENGTH });

  const apiKey = process.env.RESEND_API_KEY;
  const from = process.env.RESEND_FROM_EMAIL;
  if (!apiKey || !from) throw new Error("Roku sign-in email is not configured");
  const id = randomUUID();
  const code = randomInt(10 ** CODE_LENGTH).toString().padStart(CODE_LENGTH, "0");
  const { error: cleanupError } = await attempts(db).delete().lt("created_at", since(24 * HOUR));
  if (cleanupError) throw cleanupError;
  const { error } = await attempts(db).insert({ id, kind: "code", email, ip, code_hash: codeHash(id, code) });
  if (error) throw error;

  const send = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { Authorization: `Bearer ${apiKey}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      from, to: [email], subject: "Your Suffering Jukebox Roku sign-in code",
      text: `Enter ${code} on your Roku to sign in to Suffering Jukebox. The code is valid for 15 minutes. If you did not request it, ignore this email.`,
    }),
    signal: AbortSignal.timeout(7_000),
  });
  if (!send.ok) {
    console.error("[roku:sign-in] email delivery status", send.status);
    return reply("error");
  }
  return reply("sent", { code_length: CODE_LENGTH });
}

async function verifyCode(db: Service, email: string, code: string) {
  const { data, error } = await attempts(db).select("id,code_hash,attempts,used_at,created_at")
    .eq("email", email).eq("kind", "code").gte("created_at", since(24 * HOUR))
    .order("created_at", { ascending: false }).order("id", { ascending: false });
  if (error) throw error;
  const used = (data ?? []).reduce((sum, row) => sum + row.attempts, 0);
  if (used >= MAX_DAILY_ATTEMPTS) return reply("locked");
  const latest = data?.[0];
  if (!latest || latest.used_at || !latest.code_hash || Date.parse(latest.created_at) <= Date.now() - CODE_VALIDITY) {
    return reply("expired");
  }
  if (latest.attempts >= MAX_CODE_ATTEMPTS) return reply("too_many");

  // Reserve an attempt before checking the PIN so parallel guesses cannot
  // bypass the attempt limit. The successful request also consumes the code.
  const { data: reserved, error: reserveError } = await attempts(db).update({ attempts: latest.attempts + 1 })
    .eq("id", latest.id).eq("attempts", latest.attempts).is("used_at", null)
    .select("id").maybeSingle();
  if (reserveError) throw reserveError;
  if (!reserved) return reply("retry");
  const matches = timingSafeEqual(Buffer.from(codeHash(latest.id, code)), Buffer.from(latest.code_hash));
  if (!matches) {
    const left = Math.min(MAX_CODE_ATTEMPTS - latest.attempts - 1, MAX_DAILY_ATTEMPTS - used - 1);
    return left > 0 ? reply("wrong_code", { attempts_left: left }) : reply("too_many");
  }

  const { data: claimed, error: claimError } = await attempts(db).update({ used_at: new Date().toISOString() })
    .eq("id", latest.id).is("used_at", null).select("id").maybeSingle();
  if (claimError) throw claimError;
  if (!claimed || !await emailExists(db, email)) return reply("expired");
  // Resolve the existing account through the shared Auth admin API. The link
  // is never mailed or sent to the TV. The PIN has already verified the email.
  const { data: auth, error: authError } = await db.auth.admin.generateLink({ type: "magiclink", email });
  if (authError || !auth.user) throw authError ?? new Error("Could not resolve Roku account");
  return issueKey(db, auth.user.id);
}

export async function POST(req: NextRequest) {
  const body = await req.json().catch(() => null);
  const action = body?.action;
  if (action !== "send" && action !== "verify" && action !== "password") return reply("invalid_request");
  const ip = clientIp(req);
  if (rateLimited(`roku-auth:${action}:${ip}`, action === "send" ? 10 : 30, 10 * MINUTE)) return reply("slow_down");
  const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
  if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return reply("invalid_email");

  try {
    const db = createSjServiceClient();
    if (action === "send") return await sendCode(db, email, ip);
    if (action === "verify") {
      const code = typeof body.code === "string" ? body.code.trim() : "";
      if (!/^\d{4}$/.test(code)) return reply("invalid_code");
      return await verifyCode(db, email, code);
    }
    const password = typeof body.password === "string" ? body.password : "";
    if (!password || password.length > 200) return reply("wrong_password");
    if (await countSince(db, "email", email, "password", 15 * MINUTE) >= 8) return reply("slow_down");
    const { data, error } = await createSjAuthClient().auth.signInWithPassword({ email, password });
    if (error?.status && error.status >= 500) return reply("error");
    if (error || !data.user || !data.session) {
      const { error: logError } = await attempts(db).insert({ kind: "password", email, ip });
      if (logError) throw logError;
      return reply("wrong_password");
    }
    return await issueKey(db, data.user.id);
  } catch (error) {
    console.error("[roku:sign-in]", error instanceof Error ? error.message : "Authentication request failed");
    return reply("error");
  }
}
