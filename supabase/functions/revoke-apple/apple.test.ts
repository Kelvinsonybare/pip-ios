// Run with `node --test supabase/functions/revoke-apple/apple.test.ts` (Node 24).
import assert from "node:assert/strict";
import { test } from "node:test";
import { clientSecret, revoke } from "./apple.ts";

const pair = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
const der = Buffer.from(await crypto.subtle.exportKey("pkcs8", pair.privateKey)).toString("base64");
const credentials = {
  team: "TEAM", key: "KEY", client: "com.example.pip",
  privateKey: `-----BEGIN PRIVATE KEY-----\n${der.match(/.{1,64}/g)!.join("\n")}\n-----END PRIVATE KEY-----\n`,
};

test("the statement is signed the way Apple wants it", async () => {
  const [header, claims, signature] = (await clientSecret(credentials, 1_767_600_000_000)).split(".");
  const read = (part: string) => JSON.parse(Buffer.from(part, "base64url").toString());
  assert.deepEqual(read(header), { alg: "ES256", kid: "KEY" });
  assert.deepEqual(read(claims), {
    iss: "TEAM", iat: 1_767_600_000, exp: 1_767_600_300, aud: "https://appleid.apple.com", sub: "com.example.pip",
  });
  assert.ok(await crypto.subtle.verify(
    { name: "ECDSA", hash: "SHA-256" }, pair.publicKey, Buffer.from(signature, "base64url"),
    new TextEncoder().encode(`${header}.${claims}`)));
});

test("a code becomes a token, and the token is revoked", async () => {
  const calls: [string, Record<string, string>][] = [];
  await revoke("a-code", credentials, async (url, init) => {
    calls.push([String(url), Object.fromEntries(init!.body as URLSearchParams)]);
    return Response.json({ refresh_token: "a-token" });
  });
  assert.deepEqual(calls.map(([url]) => url), [
    "https://appleid.apple.com/auth/token", "https://appleid.apple.com/auth/revoke",
  ]);
  assert.equal(calls[0][1].code, "a-code");
  assert.equal(calls[1][1].token, "a-token");
  assert.equal(calls[1][1].client_id, "com.example.pip");
});

test("a refusal is not taken for a success", async () => {
  await assert.rejects(revoke("old", credentials, async () => new Response("invalid_grant", { status: 400 })), /invalid_grant/);
});
