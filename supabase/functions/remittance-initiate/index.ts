// Edge Function: remittance-initiate
// Déclenche la COLLECTE (deposit pawaPay) côté expéditeur pour un devis 'quoted'.
//
// Flux :
//   1. Le client envoie { remittance_id, pin_hash, payer_phone, payer_provider }
//      avec son JWT (Authorization Bearer).
//   2. RPC start_remittance_collection : valide (owner+PIN+non expiré), génère le
//      deposit_id, transitionne quoted->collecting EN BASE (atomique).
//   3. Appel pawaPay POST /v2/deposits.
//   4. Si pawaPay rejette tout de suite -> on transitionne collecting->failed.
//      Sinon on reste 'collecting' ; le webhook confirmera collected/failed.
//
// Le décaissement (remittance) n'est PAS fait ici : il est déclenché par le
// webhook une fois la collecte CONFIRMÉE (sinon on paierait avant d'être payé).

import { userClient, serviceClient, jsonResponse } from "../_shared/supabase.ts";
import { initiateDeposit } from "../_shared/pawapay.ts";

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") {
    return jsonResponse({ success: false, error: "Methode non autorisee" }, 405);
  }

  let payload: Record<string, unknown>;
  try {
    payload = await req.json();
  } catch {
    return jsonResponse({ success: false, error: "Corps JSON invalide" }, 400);
  }

  const remittanceId = String(payload.remittance_id ?? "");
  const pinHash = String(payload.pin_hash ?? "");
  const payerPhone = String(payload.payer_phone ?? "");
  const payerProvider = String(payload.payer_provider ?? "");

  if (!remittanceId || !pinHash || !payerPhone || !payerProvider) {
    return jsonResponse({ success: false, error: "Champs requis manquants" }, 400);
  }

  // Récupère l'utilisateur authentifié depuis le JWT
  const user = userClient(req);
  const { data: authData, error: authErr } = await user.auth.getUser();
  if (authErr || !authData?.user) {
    return jsonResponse({ success: false, error: "Non authentifie" }, 401);
  }
  const senderId = authData.user.id;

  // depositId idempotent pour pawaPay (UUIDv4)
  const depositId = crypto.randomUUID();

  // 1+2. Validation atomique + transition quoted->collecting (RPC sous auth.uid())
  const { data: startData, error: startErr } = await user.rpc(
    "start_remittance_collection",
    {
      p_sender_id: senderId,
      p_remittance_id: remittanceId,
      p_pin_hash: pinHash,
      p_deposit_id: depositId,
      p_payer_phone: payerPhone,
      p_payer_provider: payerProvider,
    },
  );

  if (startErr) {
    // Erreur métier (PIN, devis expiré, état...) renvoyée telle quelle
    return jsonResponse({ success: false, error: startErr.message }, 400);
  }

  const start = startData as Record<string, unknown>;

  // Si idempotent (collecte déjà lancée), on ne ré-appelle pas pawaPay
  if (start.idempotent === true) {
    return jsonResponse({ success: true, status: "collecting", idempotent: true,
      reference: start.reference });
  }

  // 3. Appel pawaPay deposit (collecte XOF côté Sénégal)
  const dep = await initiateDeposit({
    depositId,
    amount: String(start.total_charged),
    currency: String(start.send_currency),
    payerPhone,
    payerProvider,
    customerMessage: "Transfert SendMoney",
    clientReferenceId: String(start.reference),
  });

  const depStatus = String((dep.body as Record<string, unknown>).status ?? "");

  // 4. pawaPay a rejeté immédiatement -> on échoue la collecte
  if (!dep.ok || depStatus === "REJECTED") {
    const failure = (dep.body.failureReason ?? {}) as Record<string, unknown>;
    const svc = serviceClient();
    await svc.rpc("_remittance_apply_transition", {
      p_remittance_id: remittanceId,
      p_to: "failed",
      p_source: "edge",
      p_detail: {
        failure_code: failure.failureCode ?? "DEPOSIT_REJECTED",
        failure_message: failure.failureMessage ?? "Collecte refusee par pawaPay",
      },
    });
    return jsonResponse({
      success: false,
      status: "failed",
      error: failure.failureMessage ?? "Collecte refusee",
    }, 400);
  }

  // ACCEPTED (ou DUPLICATE_IGNORED) : collecte en cours, le webhook confirmera.
  return jsonResponse({
    success: true,
    status: "collecting",
    reference: start.reference,
    deposit_status: depStatus,
  });
});
