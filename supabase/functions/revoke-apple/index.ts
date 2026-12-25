// Tells Apple that somebody who signed in with them is leaving. The app calls this
// just before it deletes the account, with a fresh code from Apple.
//
// Needs these secrets (see docs/testflight.md): APPLE_TEAM_ID, APPLE_KEY_ID,
// APPLE_PRIVATE_KEY (the contents of the .p8 file) and APPLE_CLIENT_ID.
import { revoke } from "./apple.ts";

Deno.serve(async (request) => {
  const secret = (name: string) => Deno.env.get(name) ?? "";
  try {
    const { code } = await request.json();
    if (typeof code !== "string" || code === "") return new Response("No code", { status: 400 });
    await revoke(code, {
      team: secret("APPLE_TEAM_ID"),
      key: secret("APPLE_KEY_ID"),
      privateKey: secret("APPLE_PRIVATE_KEY"),
      client: secret("APPLE_CLIENT_ID"),
    });
    return new Response(null, { status: 204 });
  } catch (error) {
    console.error(error);
    return new Response("Apple did not take it", { status: 502 });
  }
});
