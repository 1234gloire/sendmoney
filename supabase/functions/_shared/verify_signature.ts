// Vérification de la signature RFC-9421 des callbacks pawaPay.
// Algo: ecdsa-p256-sha256. Clé publique: GET /v2/public-key/http.
// Doc: https://docs.pawapay.io/v2/docs/signatures
//
// Sans cette vérification, n'importe qui connaissant l'URL du webhook pourrait
// forger un "COMPLETED"/"FAILED" et déclencher de vrais mouvements d'argent.
//
// IMPORTANT (sécurité) :
//  - On exige la présence des headers de signature ; un callback non signé est
//    REJETÉ (pas de "fail-open").
//  - On vérifie aussi le Content-Digest (intégrité du corps) ET la fraîcheur
//    (Signature-Date) pour limiter le rejeu.

const MAX_SKEW_MS = 5 * 60 * 1000; // tolérance d'horloge / anti-rejeu: 5 min

// Cache mémoire de la clé publique (par id) le temps de vie de l'instance.
const keyCache = new Map<string, CryptoKey>();

function b64ToBytes(b64: string): Uint8Array {
  const bin = atob(b64);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

// Convertit une signature ECDSA DER (séquence r,s) en raw r||s (64 octets P-256),
// format attendu par WebCrypto. pawaPay signe en DER côté RFC-9421.
function derToRaw(der: Uint8Array): Uint8Array {
  // DER: 0x30 len 0x02 rlen r 0x02 slen s
  let offset = 0;
  if (der[offset++] !== 0x30) throw new Error("DER: pas de séquence");
  // longueur de séquence (ignore, peut être court)
  if (der[offset] & 0x80) offset += 1 + (der[offset] & 0x7f);
  else offset += 1;

  if (der[offset++] !== 0x02) throw new Error("DER: pas d'entier r");
  let rLen = der[offset++];
  let r = der.slice(offset, offset + rLen);
  offset += rLen;

  if (der[offset++] !== 0x02) throw new Error("DER: pas d'entier s");
  let sLen = der[offset++];
  let s = der.slice(offset, offset + sLen);

  // Retire les zéros de tête, puis pad à 32 octets
  const trim = (b: Uint8Array) => {
    let i = 0;
    while (i < b.length - 1 && b[i] === 0x00) i++;
    return b.slice(i);
  };
  const pad32 = (b: Uint8Array) => {
    b = trim(b);
    if (b.length > 32) throw new Error("DER: entier > 32 octets");
    const out = new Uint8Array(32);
    out.set(b, 32 - b.length);
    return out;
  };

  const raw = new Uint8Array(64);
  raw.set(pad32(r), 0);
  raw.set(pad32(s), 32);
  return raw;
}

// Importe une clé publique PEM (SPKI) en CryptoKey ECDSA P-256.
async function importPem(pem: string): Promise<CryptoKey> {
  const body = pem
    .replace(/-----BEGIN PUBLIC KEY-----/, "")
    .replace(/-----END PUBLIC KEY-----/, "")
    .replace(/\s+/g, "");
  const der = b64ToBytes(body);
  return await crypto.subtle.importKey(
    "spki",
    der,
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["verify"],
  );
}

// Récupère la clé publique pawaPay par id (avec cache).
async function getPublicKey(keyId: string): Promise<CryptoKey> {
  const cached = keyCache.get(keyId);
  if (cached) return cached;

  const base = Deno.env.get("PAWAPAY_BASE_URL") ?? "https://api.sandbox.pawapay.io";
  const token = Deno.env.get("PAWAPAY_API_TOKEN");
  if (!token) throw new Error("PAWAPAY_API_TOKEN manquant");

  const res = await fetch(`${base}/v2/public-key/http`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (!res.ok) throw new Error(`Récupération clé publique échouée: ${res.status}`);

  const keys = await res.json() as Array<{ id: string; key: string }>;
  for (const k of keys) {
    keyCache.set(k.id, await importPem(k.key));
  }
  const found = keyCache.get(keyId);
  if (!found) throw new Error(`Clé publique inconnue: ${keyId}`);
  return found;
}

// Parse Signature-Input: extrait la liste ordonnée des composants + alg/keyid.
// Ex: sig-pp=("@method" "@authority" ...);alg="ecdsa-p256-sha256";keyid="...";created=...
function parseSignatureInput(input: string): {
  label: string;
  components: string[];
  keyid: string;
  alg: string;
  params: string;
} {
  const eq = input.indexOf("=");
  const label = input.slice(0, eq).trim();
  const rest = input.slice(eq + 1);
  const compMatch = rest.match(/\(([^)]*)\)/);
  if (!compMatch) throw new Error("Signature-Input: composants introuvables");
  const components = compMatch[1]
    .split(/\s+/)
    .map((c) => c.replace(/^"|"$/g, ""))
    .filter(Boolean);
  const keyid = (rest.match(/keyid="([^"]+)"/) ?? [])[1] ?? "";
  const alg = (rest.match(/alg="([^"]+)"/) ?? [])[1] ?? "";
  // RFC-9421 : la valeur de "@signature-params" est TOUTE la valeur du
  // Signature-Input après le label, soit ("comp1" "comp2" ...);params.
  // (Bug précédent : on ne gardait que la partie après la parenthèse.)
  const params = rest.trim();
  return { label, components, keyid, alg, params };
}

// Extrait la valeur base64 de la signature: Signature: sig-pp=:BASE64:
function parseSignature(sig: string): Uint8Array {
  const m = sig.match(/:([^:]+):/);
  if (!m) throw new Error("Signature: format invalide");
  return b64ToBytes(m[1]);
}

// Reconstruit la base de signature RFC-9421 à partir des headers reçus.
function buildSignatureBase(
  components: string[],
  ctx: { method: string; authority: string; path: string; headers: Headers },
  signatureParamsLine: string,
): string {
  const lines: string[] = [];
  for (const comp of components) {
    let value: string | null;
    switch (comp) {
      case "@method": value = ctx.method.toUpperCase(); break;
      case "@authority": value = ctx.authority; break;
      // Supabase retire le préfixe /functions/v1 vu en interne, mais pawaPay
      // signe l'URL PUBLIQUE complète. On le réajoute s'il manque.
      case "@path":
        value = ctx.path.startsWith("/functions/v1")
            ? ctx.path
            : `/functions/v1${ctx.path}`;
        break;
      default: value = ctx.headers.get(comp); // signature-date, content-digest, content-type...
    }
    if (value === null) throw new Error(`Composant signé manquant: ${comp}`);
    lines.push(`"${comp}": ${value}`);
  }
  lines.push(`"@signature-params": ${signatureParamsLine}`);
  return lines.join("\n");
}

// Calcule le Content-Digest du corps brut et le compare au header.
async function verifyContentDigest(rawBody: string, header: string): Promise<boolean> {
  // header: sha-256=:b64: ou sha-512=:b64:
  const m = header.match(/^(sha-256|sha-512)=:([^:]+):/);
  if (!m) return false;
  const algo = m[1] === "sha-512" ? "SHA-512" : "SHA-256";
  const expected = m[2];
  const digest = await crypto.subtle.digest(
    algo,
    new TextEncoder().encode(rawBody),
  );
  const actual = btoa(String.fromCharCode(...new Uint8Array(digest)));
  return actual === expected;
}

export interface VerifyResult {
  valid: boolean;
  reason?: string;
}

// Point d'entrée : vérifie un callback pawaPay.
// rawBody = corps EXACT reçu (string), nécessaire pour le digest.
export async function verifyPawaPayCallback(
  req: Request,
  rawBody: string,
): Promise<VerifyResult> {
  const sigInput = req.headers.get("Signature-Input");
  const sig = req.headers.get("Signature");
  const digestHeader = req.headers.get("Content-Digest");
  const dateHeader = req.headers.get("Signature-Date");

  if (!sigInput || !sig || !digestHeader) {
    return { valid: false, reason: "headers de signature manquants" };
  }

  // 1. Intégrité du corps
  if (!(await verifyContentDigest(rawBody, digestHeader))) {
    return { valid: false, reason: "content-digest invalide" };
  }

  // 2. Fraîcheur (anti-rejeu)
  if (dateHeader) {
    const t = Date.parse(dateHeader);
    if (!Number.isNaN(t) && Math.abs(Date.now() - t) > MAX_SKEW_MS) {
      return { valid: false, reason: "signature expirée (date hors tolérance)" };
    }
  }

  // 3. Signature cryptographique
  let parsed;
  try {
    parsed = parseSignatureInput(sigInput);
  } catch (e) {
    return { valid: false, reason: `signature-input illisible: ${e}` };
  }

  if (parsed.alg && parsed.alg !== "ecdsa-p256-sha256") {
    return { valid: false, reason: `algo inattendu: ${parsed.alg}` };
  }

  const url = new URL(req.url);
  const base = buildSignatureBase(
    parsed.components,
    {
      method: req.method,
      authority: url.host,
      path: url.pathname,
      headers: req.headers,
    },
    parsed.params.trim(),
  );

  let key: CryptoKey;
  try {
    key = await getPublicKey(parsed.keyid);
  } catch (e) {
    return { valid: false, reason: `clé publique: ${e}` };
  }

  let rawSig: Uint8Array;
  try {
    const der = parseSignature(sig);
    // pawaPay signe en DER -> convertir en raw r||s pour WebCrypto.
    rawSig = derToRaw(der);
  } catch (e) {
    return { valid: false, reason: `signature illisible: ${e}` };
  }

  const ok = await crypto.subtle.verify(
    { name: "ECDSA", hash: "SHA-256" },
    key,
    rawSig,
    new TextEncoder().encode(base),
  );

  if (!ok) {
    // Debug : permet de comparer la base reconstruite avec ce que pawaPay a signé.
    // Activer PAWAPAY_DEBUG_SIGNATURE=true pour voir la base dans les logs.
    if (Deno.env.get("PAWAPAY_DEBUG_SIGNATURE") === "true") {
      console.log("SIG_DEBUG base =\n" + base);
      console.log("SIG_DEBUG keyid =", parsed.keyid, "| alg =", parsed.alg);
    }
    return { valid: false, reason: "signature non vérifiée" };
  }

  return { valid: true };
}
