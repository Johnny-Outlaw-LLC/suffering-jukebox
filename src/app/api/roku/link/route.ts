import { createHash, randomBytes, randomInt } from "node:crypto";
import { NextRequest, NextResponse } from "next/server";
import { hashCarKey } from "@/lib/carplay-library";
import { clientIp, rateLimited } from "@/lib/jukebox-request";
import { createSjServiceClient, getAuthUser, JUKEBOX_SCHEMA } from "@/lib/sj-admin-auth";

const CODE_ALPHABET = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ";
const CODE_LIFETIME_MS = 10 * 60_000;

function reply(body: object, status = 200) {
  return NextResponse.json(body, { status, headers: { "Cache-Control": "private, no-store" } });
}

export async function POST(req: NextRequest) {
  const body = await req.json().catch(() => null);
  const action = body?.action;
  if (action !== "start" && action !== "approve" && action !== "poll") {
    return reply({ error: "Invalid Roku request." }, 400);
  }
  const limit = action === "poll" ? 110 : 20;
  const windowMs = action === "start" ? CODE_LIFETIME_MS : 60_000;
  if (rateLimited(`roku:${action}:${clientIp(req)}`, limit, windowMs)) {
    return reply({ error: "Try again in a moment." }, 429);
  }

  try {
    const now = new Date().toISOString();
    if (action === "start") {
      const db = createSjServiceClient().schema(JUKEBOX_SCHEMA);
      const deviceCode = randomBytes(32).toString("base64url");
      const expiresAt = new Date(Date.now() + CODE_LIFETIME_MS).toISOString();
      const { error: cleanupError } = await db.from("roku_link_codes").delete().lte("expires_at", now);
      if (cleanupError) throw cleanupError;
      for (let attempt = 0; attempt < 3; attempt++) {
        const userCode = Array.from({ length: 8 }, () => CODE_ALPHABET[randomInt(CODE_ALPHABET.length)]).join("");
        const { error } = await db.from("roku_link_codes").insert({
          device_code_hash: hashCarKey(deviceCode), user_code: userCode, expires_at: expiresAt,
        });
        if (!error) return reply({ deviceCode, userCode });
        if (error.code !== "23505") throw error;
      }
      throw new Error("Roku code collision");
    }

    if (action === "approve") {
      const user = await getAuthUser(req);
      if (!user) return reply({ error: "Sign in to link your Roku." }, 401);
      const code = typeof body.code === "string" ? body.code.toUpperCase().replace(/[\s-]/g, "") : "";
      if (!/^[2-9A-HJ-NP-Z]{8}$/.test(code)) return reply({ error: "Enter the eight characters shown on your TV." }, 400);
      const db = createSjServiceClient().schema(JUKEBOX_SCHEMA);
      const { data, error } = await db.from("roku_link_codes").update({ user_id: user.id })
        .eq("user_code", code).is("user_id", null).gt("expires_at", now)
        .select("user_code").maybeSingle();
      if (error) throw error;
      if (!data) return reply({ error: "That code has expired or was already used. Check your TV." }, 404);
      return reply({ ok: true });
    }

    const deviceCode = body.deviceCode;
    if (typeof deviceCode !== "string" || !/^[A-Za-z0-9_-]{43}$/.test(deviceCode)) {
      return reply({ status: "expired" });
    }
    const db = createSjServiceClient().schema(JUKEBOX_SCHEMA);
    const codeHash = hashCarKey(deviceCode);
    const { data, error } = await db.from("roku_link_codes").select("user_id")
      .eq("device_code_hash", codeHash).gt("expires_at", now).maybeSingle();
    if (error) throw error;
    if (!data) return reply({ status: "expired" });
    if (!data.user_id) return reply({ status: "pending" });

    // A lost response can be retrieved by the same TV. The database stores
    // only the key's hash, and a later poll never reactivates a revoked key.
    const key = createHash("sha256").update("suffering-jukebox-roku-v1:").update(deviceCode).digest("base64url");
    const { error: keyError } = await db.from("carplay_keys").upsert({
      user_id: data.user_id, token_hash: hashCarKey(key), device_id: `roku-${codeHash.slice(0, 24)}`,
    }, { onConflict: "token_hash", ignoreDuplicates: true });
    if (keyError) throw keyError;
    return reply({ status: "approved", key });
  } catch (error) {
    console.error("[roku:link]", error);
    return reply({ error: "Could not link the Roku right now." }, 500);
  }
}
