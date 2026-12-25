export type Credentials = { team: string; key: string; privateKey: string; client: string };

const base64url = (data: Uint8Array | string) => {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : data;
  return btoa(String.fromCharCode(...bytes)).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
};

/** The signed statement that Apple takes instead of a password. */
export async function clientSecret({ team, key, privateKey, client }: Credentials, now = Date.now()) {
  const der = atob(privateKey.replace(/-----[^-]+-----|\s/g, ""));
  const signer = await crypto.subtle.importKey(
    "pkcs8", Uint8Array.from(der, (c) => c.charCodeAt(0)), { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const issued = Math.floor(now / 1000);
  const claims = { iss: team, iat: issued, exp: issued + 300, aud: "https://appleid.apple.com", sub: client };
  const text = `${base64url(JSON.stringify({ alg: "ES256", kid: key }))}.${base64url(JSON.stringify(claims))}`;
  const signature = await crypto.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" }, signer, new TextEncoder().encode(text));
  return `${text}.${base64url(new Uint8Array(signature))}`;
}

/** Trades the code for a token, and has Apple forget that token. */
export async function revoke(code: string, credentials: Credentials, send: typeof fetch = fetch) {
  const identity = { client_id: credentials.client, client_secret: await clientSecret(credentials) };
  const post = async (path: string, form: Record<string, string>) => {
    const answer = await send(`https://appleid.apple.com/auth/${path}`, {
      method: "POST",
      body: new URLSearchParams({ ...identity, ...form }),
    });
    if (!answer.ok) throw new Error(`${path}: ${answer.status} ${await answer.text()}`);
    return answer;
  };
  const { refresh_token } = await (await post("token", { code, grant_type: "authorization_code" })).json();
  await post("revoke", { token: refresh_token, token_type_hint: "refresh_token" });
}
