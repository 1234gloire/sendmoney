// Edge Function: pawapay-webhook
// Reçoit les callbacks pawaPay (deposit + remittance) et fait avancer la machine
// à états. C'est le cœur de l'orchestration.
//
// ⚠️ SÉCURITÉ : en sandbox on accepte le callback tel quel. AVANT LA PROD, il
// FAUT vérifier la signature RFC-9421 (headers Signature/Signature-Input/
// Content-Digest) avec la clé publique pawaPay (endpoint Public Keys). Sans ça,
// n'importe qui pourrait forger un "completed". Voir docs.pawapay.io/v2/docs/signatures
//
// Scénarios gérés :
//   - Deposit COMPLETED   -> collecting->collected, puis on lance la remittance
//   - Deposit FAILED      -> collecting->failed
//   - Remittance COMPLETED-> disbursing->completed (fin heureuse)
//   - Remittance FAILED   -> disbursing->refund_pending (collecte OK / payout KO)
//                            => déclenche un remboursement (refund pawaPay)
//
// pawaPay peut renvoyer un callback plusieurs fois -> tout est idempotent.

import { serviceClient, jsonResponse } from "../_shared/supabase.ts";
import { initiateRemittance, initiateRefund } from "../_shared/pawapay.ts";
import { verifyPawaPayCallback } from "../_shared/verify_signature.ts";
import { SupabaseClient } from "jsr:@supabase/supabase-js@2";

// Déclenche le remboursement du deposit collecté quand un décaissement échoue.
// Le transfert est déjà passé en 'refund_pending'. On rembourse total_charged
// (montant + frais) en send_currency : on ne garde pas les frais sur un échec.
// Idempotent : set_remittance_refund_id refuse un second refund_id.
async function triggerRefund(
  svc: SupabaseClient,
  remId: string,
  rem: Record<string, unknown>,
): Promise<void> {
  const depositId = rem.pawapay_deposit_id ? String(rem.pawapay_deposit_id) : null;
  if (!depositId) {
    console.error("Refund impossible : pas de deposit_id", { remId });
    return;
  }

  const refundId = crypto.randomUUID();
  const { data, error } = await svc.rpc("set_remittance_refund_id", {
    p_remittance_id: remId,
    p_refund_id: refundId,
  });
  if (error) {
    console.error("set_remittance_refund_id a échoué", { remId, error });
    return;
  }
  // Un refund_id existait déjà -> remboursement déjà lancé, on n'en relance pas.
  if ((data as Record<string, unknown>)?.idempotent === true) return;

  const refund = await initiateRefund({
    refundId,
    depositId,
    amount: String(rem.total_charged),
    currency: String(rem.send_currency),
    clientReferenceId: String(rem.reference),
  });

  const status = String((refund.body as Record<string, unknown>).status ?? "");
  if (!refund.ok || status === "REJECTED") {
    const f = (refund.body.failureReason ?? {}) as Record<string, unknown>;
    console.error("Refund rejeté par pawaPay", { remId, refundId, failure: f });
    // Le transfert reste en 'refund_pending' : à traiter manuellement / réessayer.
  }
  // ACCEPTED -> le callback refund fera refund_pending->refunded.
}

// Construit l'objet sender KYC requis par pawaPay pour la remittance.
// ⚠️ TODO PROD CONFORMITÉ : ces valeurs sont actuellement EN DUR pour valider la
// chaîne. En production réelle, il FAUT les remplacer par les vraies données KYC
// de l'expéditeur (collectées via le flux KYC + stockées dans profiles/kyc).
// pawaPay vérifie ces champs pour la conformité LCB-FT des transferts.
function buildSender(rem: Record<string, unknown>): Record<string, unknown> {
  const payerPhone = String(
    (rem.metadata as Record<string, unknown> | undefined)?.payer_phone ??
      "221770000000",
  );
  return {
    transactionDetails: {
      transactionReference: String(rem.reference),
      originalAmount: String(rem.send_amount),
      originalCurrency: String(rem.send_currency),
      buyFxRate: String(rem.fx_rate),
      senderFees: "0",
      purposeOfFunds: "FAMILY_SUPPORT",
      sourceOfFunds: "SALARY",
    },
    senderDetails: {
      firstName: "Expediteur",
      lastName: "SendMoney",
      nationality: "SEN",              // ISO 3166-1 alpha-3
      phoneNumber: payerPhone,
      gender: "MALE",
      dateOfBirth: "1990-01-01",
      placeOfBirth: "Dakar",
      occupation: "Commercant",
      relationshipRecipient: "OTHER",
      address: {
        addressLine: "Avenue Cheikh Anta Diop",
        postalCode: "10000",
        city: "Dakar",
        country: "SEN",
      },
      identification: {
        type: "NATIONAL_ID",
        number: "0000000000000",
      },
    },
  };
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") {
    return jsonResponse({ success: false, error: "Methode non autorisee" }, 405);
  }

  // Lit le corps BRUT (nécessaire pour le content-digest de la signature).
  const rawBody = await req.text();

  // Vérification de signature RFC-9421. Désactivable en sandbox uniquement via
  // PAWAPAY_SKIP_SIGNATURE=true (à NE JAMAIS mettre en prod).
  const skipSig = Deno.env.get("PAWAPAY_SKIP_SIGNATURE") === "true";
  if (!skipSig) {
    const verdict = await verifyPawaPayCallback(req, rawBody);
    if (!verdict.valid) {
      console.error("Callback signature rejetée", { reason: verdict.reason });
      return jsonResponse({ success: false, error: "signature invalide" }, 401);
    }
  }

  let event: Record<string, unknown>;
  try {
    event = JSON.parse(rawBody);
  } catch {
    return jsonResponse({ success: false, error: "Corps invalide" }, 400);
  }

  const svc = serviceClient();

  const status = String(event.status ?? "").toUpperCase();
  const failureReason = (event.failureReason ?? {}) as Record<string, unknown>;

  // ─── Callback REFUND ─────────────────────────────────────────────────────────
  // À traiter EN PREMIER : un callback refund porte AUSSI un depositId (le deposit
  // remboursé). Sans ce court-circuit, on le confondrait avec une collecte réussie.
  const refundId = event.refundId ? String(event.refundId) : null;
  if (refundId) {
    const { data: rLookup } = await svc.rpc("get_remittance_by_refund_id", {
      p_refund_id: refundId,
    });
    const rRem = rLookup as Record<string, unknown> | null;
    if (!rRem || rRem.success !== true) {
      console.error("Callback refund non corrélé", { refundId });
      return jsonResponse({ success: false, error: "not_correlated" }, 200);
    }
    const rId = String(rRem.id);
    if (status === "COMPLETED") {
      await svc.rpc("_remittance_apply_transition", {
        p_remittance_id: rId, p_to: "refunded", p_source: "webhook",
        p_detail: { refund_id: refundId },
      });
      return jsonResponse({ success: true, status: "refunded" }, 200);
    }
    if (status === "FAILED") {
      // Le remboursement lui-même a échoué -> reste en refund_pending pour
      // traitement manuel. On journalise via un événement.
      console.error("Refund FAILED chez pawaPay", { refundId, failureReason });
      return jsonResponse({ success: true, status: "refund_pending", note: "refund failed" }, 200);
    }
    return jsonResponse({ success: true, note: "refund status ignoré: " + status }, 200);
  }

  // pawaPay envoie depositId OU remittanceId selon le type de callback.
  const depositId = event.depositId ? String(event.depositId) : null;
  const remittanceIdPp = event.remittanceId ? String(event.remittanceId) : null;

  // Corrèle le callback à notre transfert
  const { data: lookup, error: lookErr } = await svc.rpc(
    "get_remittance_for_pawapay",
    { p_deposit_id: depositId, p_remittance_id: remittanceIdPp },
  );
  if (lookErr || !lookup || (lookup as Record<string, unknown>).success !== true) {
    // On répond 200 pour éviter que pawaPay ne re-tente indéfiniment un callback
    // qu'on ne sait pas corréler, mais on log côté Supabase.
    console.error("Callback non corrélé", { depositId, remittanceIdPp, lookErr });
    return jsonResponse({ success: false, error: "not_correlated" }, 200);
  }

  const rem = lookup as Record<string, unknown>;
  const remId = String(rem.id);

  // ─── Callback DEPOSIT (collecte) ─────────────────────────────────────────────
  if (depositId) {
    if (status === "COMPLETED") {
      // collecting -> collected (idempotent)
      await svc.rpc("_remittance_apply_transition", {
        p_remittance_id: remId, p_to: "collected", p_source: "webhook",
        p_detail: { deposit_status: status },
      });

      // Génère l'ID remittance pawaPay + transitionne collected->disbursing
      const ppRemittanceId = crypto.randomUUID();
      const { error: disbErr } = await svc.rpc("set_remittance_disbursement", {
        p_remittance_id: remId,
        p_pawapay_remittance_id: ppRemittanceId,
      });
      if (disbErr) {
        // Déjà en disbursing (callback rejoué) -> rien à faire
        return jsonResponse({ success: true, note: "disbursement déjà initié" }, 200);
      }

      // pawaPay exige prénom ET nom du bénéficiaire. Si l'un manque (nom saisi
      // en un seul mot), on complète avec l'autre pour satisfaire la validation.
      const recFirst = rem.recipient_first_name
        ? String(rem.recipient_first_name)
        : "";
      const recLast = rem.recipient_last_name
        ? String(rem.recipient_last_name)
        : "";
      const firstName = recFirst || recLast || "Beneficiaire";
      const lastName = recLast || recFirst || "Beneficiaire";

      // Lance le décaissement vers le bénéficiaire au Congo
      const out = await initiateRemittance({
        remittanceId: ppRemittanceId,
        amount: String(rem.receive_amount),
        currency: String(rem.receive_currency),
        recipientPhone: String(rem.recipient_phone),
        recipientProvider: String(rem.recipient_provider ?? ""),
        recipientFirstName: firstName,
        recipientLastName: lastName,
        sender: buildSender(rem),
        customerMessage: "Transfert SendMoney",
      });

      const outStatus = String((out.body as Record<string, unknown>).status ?? "");
      if (!out.ok || outStatus === "REJECTED") {
        // Décaissement refusé immédiatement -> remboursement requis
        const f = (out.body.failureReason ?? {}) as Record<string, unknown>;
        await svc.rpc("_remittance_apply_transition", {
          p_remittance_id: remId, p_to: "refund_pending", p_source: "webhook",
          p_detail: {
            failure_code: f.failureCode ?? "REMITTANCE_REJECTED",
            failure_message: f.failureMessage ?? "Decaissement refuse",
          },
        });
        await triggerRefund(svc, remId, rem);
        return jsonResponse({ success: true, status: "refund_pending" }, 200);
      }

      // Décaissement accepté -> on attend son propre callback (COMPLETED/FAILED)
      return jsonResponse({ success: true, status: "disbursing" }, 200);
    }

    if (status === "FAILED") {
      await svc.rpc("_remittance_apply_transition", {
        p_remittance_id: remId, p_to: "failed", p_source: "webhook",
        p_detail: {
          failure_code: failureReason.failureCode ?? "DEPOSIT_FAILED",
          failure_message: failureReason.failureMessage ?? "Collecte echouee",
        },
      });
      return jsonResponse({ success: true, status: "failed" }, 200);
    }

    return jsonResponse({ success: true, note: "deposit status ignoré: " + status }, 200);
  }

  // ─── Callback REMITTANCE (décaissement) ──────────────────────────────────────
  if (remittanceIdPp) {
    if (status === "COMPLETED") {
      await svc.rpc("_remittance_apply_transition", {
        p_remittance_id: remId, p_to: "completed", p_source: "webhook",
        p_detail: { remittance_status: status },
      });
      return jsonResponse({ success: true, status: "completed" }, 200);
    }

    if (status === "FAILED") {
      // Collecte OK mais décaissement échoué -> remboursement
      await svc.rpc("_remittance_apply_transition", {
        p_remittance_id: remId, p_to: "refund_pending", p_source: "webhook",
        p_detail: {
          failure_code: failureReason.failureCode ?? "REMITTANCE_FAILED",
          failure_message: failureReason.failureMessage ?? "Decaissement echoue",
        },
      });
      await triggerRefund(svc, remId, rem);
      return jsonResponse({ success: true, status: "refund_pending" }, 200);
    }

    return jsonResponse({ success: true, note: "remittance status ignoré: " + status }, 200);
  }

  return jsonResponse({ success: false, error: "callback sans identifiant" }, 200);
});
