// Client pawaPay partagé (sandbox/prod selon PAWAPAY_BASE_URL).
// Doc: https://docs.pawapay.io/v2  — deposits, remittances, status.
// Auth: Authorization: Bearer <token>. Signature RFC-9421 = optionnelle (non
// activée ici pour le sandbox ; à ajouter avant la prod si tu actives le signing).

export interface PawaPayResult {
  ok: boolean;
  httpStatus: number;
  body: Record<string, unknown>;
}

function baseUrl(): string {
  // Defaut sandbox. En prod, mettre PAWAPAY_BASE_URL=https://api.pawapay.io
  return Deno.env.get("PAWAPAY_BASE_URL") ?? "https://api.sandbox.pawapay.io";
}

function token(): string {
  const t = Deno.env.get("PAWAPAY_API_TOKEN");
  if (!t) throw new Error("PAWAPAY_API_TOKEN manquant dans les secrets");
  return t;
}

async function post(path: string, payload: unknown): Promise<PawaPayResult> {
  const res = await fetch(`${baseUrl()}${path}`, {
    method: "POST",
    headers: {
      "Authorization": `Bearer ${token()}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(payload),
  });
  const body = await res.json().catch(() => ({}));
  return { ok: res.ok, httpStatus: res.status, body };
}

async function get(path: string): Promise<PawaPayResult> {
  const res = await fetch(`${baseUrl()}${path}`, {
    method: "GET",
    headers: { "Authorization": `Bearer ${token()}` },
  });
  const body = await res.json().catch(() => ({}));
  return { ok: res.ok, httpStatus: res.status, body };
}

// POST /v2/deposits — collecte (payin) côté expéditeur.
export function initiateDeposit(args: {
  depositId: string;
  amount: string;          // string, jusqu'à 3 décimales (cf doc)
  currency: string;        // ISO 4217, ex 'XOF'
  payerPhone: string;      // MSISDN, sans 0 initial, indicatif inclus
  payerProvider: string;   // ex 'ORANGE_SEN' (valeur exacte via active-configuration)
  customerMessage?: string;
  clientReferenceId?: string;
}): Promise<PawaPayResult> {
  return post("/v2/deposits", {
    depositId: args.depositId,
    payer: {
      type: "MMO",
      accountDetails: {
        phoneNumber: args.payerPhone,
        provider: args.payerProvider,
      },
    },
    amount: args.amount,
    currency: args.currency,
    ...(args.customerMessage ? { customerMessage: args.customerMessage } : {}),
    ...(args.clientReferenceId ? { clientReferenceId: args.clientReferenceId } : {}),
  });
}

// POST /v2/remittances — décaissement transfrontalier vers le bénéficiaire.
export function initiateRemittance(args: {
  remittanceId: string;
  amount: string;
  currency: string;        // receive_currency, ex 'XAF'
  recipientPhone: string;
  recipientProvider: string;
  recipientFirstName?: string;
  recipientLastName?: string;
  // KYC expéditeur — requis par pawaPay pour la conformité remittance.
  sender: Record<string, unknown>;
  customerMessage?: string;
  // NB: l'endpoint /v2/remittances n'accepte PAS clientReferenceId (contrairement
  // au deposit). On ne l'inclut donc pas ici.
}): Promise<PawaPayResult> {
  return post("/v2/remittances", {
    remittanceId: args.remittanceId,
    recipient: {
      type: "MMO",
      accountDetails: {
        phoneNumber: args.recipientPhone,
        provider: args.recipientProvider,
      },
      recipientDetails: {
        firstName: args.recipientFirstName ?? "",
        lastName: args.recipientLastName ?? "",
      },
    },
    sender: args.sender,
    amount: args.amount,
    currency: args.currency,
    ...(args.customerMessage ? { customerMessage: args.customerMessage } : {}),
  });
}

// POST /v2/refunds — rembourse un deposit collecté (cas: payout échoué).
// amount + currency sont REQUIS par pawaPay (pas de full-refund automatique).
export function initiateRefund(args: {
  refundId: string;
  depositId: string;       // le deposit à rembourser
  amount: string;          // montant à rembourser (ex: total_charged)
  currency: string;        // send_currency
  clientReferenceId?: string;
}): Promise<PawaPayResult> {
  return post("/v2/refunds", {
    refundId: args.refundId,
    depositId: args.depositId,
    amount: args.amount,
    currency: args.currency,
    ...(args.clientReferenceId ? { clientReferenceId: args.clientReferenceId } : {}),
  });
}

export function checkDepositStatus(depositId: string): Promise<PawaPayResult> {
  return get(`/v2/deposits/${depositId}`);
}

export function checkRemittanceStatus(remittanceId: string): Promise<PawaPayResult> {
  return get(`/v2/remittances/${remittanceId}`);
}
