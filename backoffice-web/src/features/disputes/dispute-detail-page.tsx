import { useEffect, useMemo, useState } from "react";
import { useMutation, useQuery } from "@tanstack/react-query";
import { ArrowLeft, CircleDollarSign, ReceiptText, RefreshCw, ShieldAlert, UserRound } from "lucide-react";
import { Link, useParams } from "react-router-dom";
import { useAuth } from "../auth/auth-context";
import { queryClient } from "../../lib/query-client";
import { callRpc } from "../../lib/rpc";
import type { DisputeDetailResponse } from "../../lib/types";
import { formatDateTime, formatMoney, parseError } from "../../lib/utils";
import { ActionError, Badge, DetailCard, DetailGrid, DetailItem, EmptyState, Modal, Panel, QueryState, StatCard } from "../../components/ui";

type DisputeDialog =
  | { type: "status"; nextStatus: "investigating" | "resolved" | "rejected" }
  | { type: "note" }
  | { type: "reverse" }
  | null;

export function DisputeDetailPage() {
  const { disputeId = "" } = useParams();
  const { role } = useAuth();
  const [dialog, setDialog] = useState<DisputeDialog>(null);
  const [actionError, setActionError] = useState<string | null>(null);

  const query = useQuery({
    queryKey: ["dispute-detail", disputeId],
    enabled: Boolean(disputeId),
    queryFn: () =>
      callRpc<DisputeDetailResponse>("admin_get_dispute", {
        p_dispute_id: disputeId,
      }),
  });

  const refreshQueries = async () => {
    await Promise.all([
      queryClient.invalidateQueries({ queryKey: ["disputes"] }),
      queryClient.invalidateQueries({ queryKey: ["transactions"] }),
      queryClient.invalidateQueries({ queryKey: ["dispute-detail", disputeId] }),
    ]);
  };

  const statusMutation = useMutation({
    mutationFn: (payload: { nextStatus: string; note?: string }) =>
      callRpc("admin_update_dispute_status", {
        p_dispute_id: disputeId,
        p_new_status: payload.nextStatus,
        ...(payload.note ? { p_note: payload.note } : {}),
      }),
    onSuccess: async () => {
      setActionError(null);
      setDialog(null);
      await refreshQueries();
    },
    onError: (error) => setActionError(parseError(error)),
  });

  const noteMutation = useMutation({
    mutationFn: (payload: { content: string; isInternal: boolean }) =>
      callRpc("admin_add_dispute_note", {
        p_dispute_id: disputeId,
        p_content: payload.content,
        p_is_internal: payload.isInternal,
      }),
    onSuccess: async () => {
      setActionError(null);
      setDialog(null);
      await refreshQueries();
    },
    onError: (error) => setActionError(parseError(error)),
  });

  const reverseMutation = useMutation({
    mutationFn: (reason: string) =>
      callRpc("admin_reverse_transaction", {
        p_dispute_id: disputeId,
        p_reason: reason,
      }),
    onSuccess: async () => {
      setActionError(null);
      setDialog(null);
      await refreshQueries();
    },
    onError: (error) => setActionError(parseError(error)),
  });

  const detail = query.data?.dispute;
  const notes = query.data?.notes ?? [];

  const canReverse =
    role === "admin" &&
    detail?.status !== "reversed" &&
    detail?.status !== "resolved" &&
    detail?.status !== "rejected" &&
    (detail?.tx_type === "transfer" || detail?.tx_type === "payment");

  const summaryCards = useMemo(
    () => [
      {
        label: "Montant",
        value: formatMoney(detail?.tx_amount ?? 0),
        hint: `Frais ${formatMoney(detail?.tx_fees ?? 0)}`,
      },
      {
        label: "Type transaction",
        value: detail?.tx_type ?? "—",
        hint: detail?.tx_reference ?? "Référence indisponible",
      },
      {
        label: "Statut dossier",
        value: statusLabel(detail?.status),
        hint: detail?.resolution_note ? "Avec note de résolution" : "Toujours ouvert",
      },
      {
        label: "Créé le",
        value: detail?.created_at ? formatDateTime(detail.created_at) : "—",
        hint: detail?.updated_at ? `Maj ${formatDateTime(detail.updated_at)}` : "—",
      },
    ],
    [detail],
  );

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="space-y-2">
          <Link
            to="/disputes"
            className="inline-flex items-center gap-2 text-sm text-slate-400 transition hover:text-white"
          >
            <ArrowLeft className="size-4" />
            Retour aux incidents
          </Link>
          <div>
            <h2 className="text-2xl font-semibold text-white">
              {detail?.tx_reference || "Dossier incident"}
            </h2>
            <p className="mt-1 text-sm text-slate-400">
              {typeLabel(detail?.type)} · {detail?.id || disputeId}
            </p>
          </div>
        </div>
        {detail && (
          <div className="flex flex-wrap gap-2">
            <Badge tone={statusTone(detail.status)}>{statusLabel(detail.status)}</Badge>
            <Badge tone="info">{detail.tx_type}</Badge>
          </div>
        )}
      </div>

      <QueryState isLoading={query.isLoading} error={query.error?.message} />

      {!query.isLoading && !query.error && !detail && (
        <EmptyState
          title="Dossier introuvable"
          message="Le détail de l’incident n’a pas pu être chargé."
        />
      )}

      {detail && (
        <>
          <ActionError message={actionError} />

          <div className="grid gap-4 xl:grid-cols-4">
            {summaryCards.map((item) => (
              <StatCard
                key={item.label}
                label={item.label}
                value={item.value}
                hint={item.hint}
              />
            ))}
          </div>

          <div className="grid gap-6 xl:grid-cols-[1.55fr_1fr]">
            <div className="space-y-6">
              <Panel title="Contexte du dossier" subtitle="Reporter, transaction concernée et éventuel reversal.">
                <div className="space-y-6">
                  <DetailCard title="Signalement">
                    <DetailGrid>
                      <DetailItem label="Reporter" value={detail.reporter_name || "—"} />
                      <DetailItem label="Téléphone" value={detail.reporter_phone || "—"} />
                      <DetailItem label="Type" value={typeLabel(detail.type)} />
                      <DetailItem label="Description" value={detail.description || "—"} className="sm:col-span-2" />
                      {detail.reporter_id && (
                        <DetailItem
                          label="Compte reporter"
                          value={
                            <Link
                              to={`/users/${detail.reporter_id}`}
                              className="text-accent transition hover:underline"
                            >
                              Ouvrir la fiche utilisateur
                            </Link>
                          }
                          className="sm:col-span-2"
                        />
                      )}
                    </DetailGrid>
                  </DetailCard>

                  <DetailCard title="Transaction source">
                    <DetailGrid>
                      <DetailItem label="Référence" value={detail.tx_reference || "—"} />
                      <DetailItem label="Type" value={detail.tx_type || "—"} />
                      <DetailItem label="Montant" value={formatMoney(detail.tx_amount ?? 0)} />
                      <DetailItem label="Frais" value={formatMoney(detail.tx_fees ?? 0)} />
                      <DetailItem label="Statut TX" value={detail.tx_status || "—"} />
                      <DetailItem
                        label="Date transaction"
                        value={detail.tx_date ? formatDateTime(detail.tx_date) : "—"}
                      />
                      <DetailItem
                        label="Destinataire original"
                        value={detail.tx_receiver_name || "—"}
                        className="sm:col-span-2"
                      />
                    </DetailGrid>
                  </DetailCard>

                  {(detail.reversal_id || detail.reversal_reason) && (
                    <DetailCard title="Reversal">
                      <DetailGrid>
                        <DetailItem label="Reversal ID" value={detail.reversal_id || "—"} />
                        <DetailItem
                          label="Exécuté par"
                          value={detail.reversal_executed_by || "—"}
                        />
                        <DetailItem
                          label="Date"
                          value={
                            detail.reversal_date
                              ? formatDateTime(detail.reversal_date)
                              : "—"
                          }
                        />
                        <DetailItem
                          label="Motif"
                          value={detail.reversal_reason || "—"}
                          className="sm:col-span-2"
                        />
                      </DetailGrid>
                    </DetailCard>
                  )}
                </div>
              </Panel>

              <Panel title="Journal des notes" subtitle="Suivi interne du traitement et des décisions.">
                {notes.length === 0 ? (
                  <EmptyState
                    title="Aucune note"
                    message="Le dossier n’a pas encore de trace de suivi."
                  />
                ) : (
                  <div className="space-y-3">
                    {notes.map((note) => (
                      <div key={note.id} className="panel-soft p-4">
                        <div className="flex flex-wrap items-center justify-between gap-3">
                          <div className="flex flex-wrap items-center gap-2">
                            <Badge tone={note.is_internal ? "warning" : "info"}>
                              {note.is_internal ? "Interne" : "Visible"}
                            </Badge>
                            <span className="text-sm font-medium text-white">
                              {note.author_name || "Inconnu"}
                            </span>
                          </div>
                          <span className="text-xs text-slate-500">
                            {formatDateTime(note.created_at)}
                          </span>
                        </div>
                        <p className="mt-3 whitespace-pre-wrap text-sm text-slate-200">
                          {note.content}
                        </p>
                      </div>
                    ))}
                  </div>
                )}
              </Panel>
            </div>

            <div className="space-y-6">
              <Panel title="Actions dossier" subtitle="Workflow support/admin sur l’incident.">
                <div className="space-y-3">
                  {detail.status === "open" && (
                    <button
                      className="button-secondary w-full justify-start gap-2"
                      onClick={() => {
                        setActionError(null);
                        setDialog({ type: "status", nextStatus: "investigating" });
                      }}
                    >
                      <ShieldAlert className="size-4" />
                      Passer en investigation
                    </button>
                  )}
                  {(detail.status === "open" || detail.status === "investigating") && (
                    <>
                      <button
                        className="button-secondary w-full justify-start gap-2"
                        onClick={() => {
                          setActionError(null);
                          setDialog({ type: "status", nextStatus: "resolved" });
                        }}
                      >
                        <ReceiptText className="size-4" />
                        Marquer comme résolu
                      </button>
                      <button
                        className="button-secondary w-full justify-start gap-2"
                        onClick={() => {
                          setActionError(null);
                          setDialog({ type: "status", nextStatus: "rejected" });
                        }}
                      >
                        <ShieldAlert className="size-4" />
                        Rejeter le dossier
                      </button>
                    </>
                  )}
                  <button
                    className="button-secondary w-full justify-start gap-2"
                    onClick={() => {
                      setActionError(null);
                      setDialog({ type: "note" });
                    }}
                  >
                    <UserRound className="size-4" />
                    Ajouter une note
                  </button>
                  {canReverse && (
                    <button
                      className="button-primary w-full justify-start gap-2"
                      onClick={() => {
                        setActionError(null);
                        setDialog({ type: "reverse" });
                      }}
                    >
                      <RefreshCw className="size-4" />
                      Lancer un reversal
                    </button>
                  )}
                </div>
              </Panel>

              <Panel title="Raccourcis" subtitle="Navigation de supervision.">
                <div className="space-y-3">
                  {detail.reporter_id && (
                    <Link
                      to={`/users/${detail.reporter_id}`}
                      className="button-secondary w-full justify-start gap-2"
                    >
                      <UserRound className="size-4" />
                      Ouvrir le reporter
                    </Link>
                  )}
                  <Link
                    to="/transactions"
                    className="button-secondary w-full justify-start gap-2"
                  >
                    <CircleDollarSign className="size-4" />
                    Revenir aux transactions
                  </Link>
                </div>
              </Panel>
            </div>
          </div>
        </>
      )}

      <DisputeStatusDialog
        open={dialog?.type === "status"}
        nextStatus={dialog?.type === "status" ? dialog.nextStatus : undefined}
        isPending={statusMutation.isPending}
        onClose={() => setDialog(null)}
        onConfirm={async (note) => {
          if (dialog?.type !== "status") return;
          await statusMutation.mutateAsync({
            nextStatus: dialog.nextStatus,
            note,
          });
        }}
      />

      <DisputeNoteDialog
        open={dialog?.type === "note"}
        isPending={noteMutation.isPending}
        onClose={() => setDialog(null)}
        onConfirm={async (content, isInternal) => {
          await noteMutation.mutateAsync({ content, isInternal });
        }}
      />

      <DisputeReverseDialog
        open={dialog?.type === "reverse"}
        isPending={reverseMutation.isPending}
        onClose={() => setDialog(null)}
        onConfirm={async (reason) => {
          await reverseMutation.mutateAsync(reason);
        }}
      />
    </div>
  );
}

function DisputeStatusDialog(props: {
  open: boolean;
  nextStatus?: "investigating" | "resolved" | "rejected";
  isPending: boolean;
  onClose: () => void;
  onConfirm: (note?: string) => Promise<unknown>;
}) {
  const [note, setNote] = useState("");

  const title = props.nextStatus === "investigating"
    ? "Passer en investigation"
    : props.nextStatus === "resolved"
      ? "Résoudre le dossier"
      : "Rejeter le dossier";

  return (
    <Modal
      open={props.open}
      title={title}
      description="Ajoute une trace interne de changement d’état sur le dossier."
      onClose={() => {
        if (!props.isPending) {
          setNote("");
          props.onClose();
        }
      }}
      footer={
        <>
          <button
            className="button-secondary"
            disabled={props.isPending}
            onClick={() => {
              setNote("");
              props.onClose();
            }}
          >
            Annuler
          </button>
          <button
            className="button-primary"
            disabled={props.isPending}
            onClick={async () => {
              await props.onConfirm(note.trim() || undefined);
              setNote("");
            }}
          >
            Confirmer
          </button>
        </>
      }
    >
      <label className="block">
        <span className="mb-2 block text-sm font-medium text-slate-300">
          Note interne optionnelle
        </span>
        <textarea
          className="textarea"
          value={note}
          onChange={(event) => setNote(event.target.value)}
          placeholder="Expliquez le contexte ou la décision."
        />
      </label>
    </Modal>
  );
}

function DisputeNoteDialog(props: {
  open: boolean;
  isPending: boolean;
  onClose: () => void;
  onConfirm: (content: string, isInternal: boolean) => Promise<unknown>;
}) {
  const [content, setContent] = useState("");
  const [isInternal, setIsInternal] = useState(true);

  useEffect(() => {
    if (!props.open) {
      setContent("");
      setIsInternal(true);
    }
  }, [props.open]);

  return (
    <Modal
      open={props.open}
      title="Ajouter une note"
      description="Les notes servent au suivi opérationnel du dossier."
      onClose={props.onClose}
      footer={
        <>
          <button className="button-secondary" disabled={props.isPending} onClick={props.onClose}>
            Annuler
          </button>
          <button
            className="button-primary"
            disabled={props.isPending || content.trim().length < 2}
            onClick={async () => {
              await props.onConfirm(content.trim(), isInternal);
              setContent("");
              setIsInternal(true);
            }}
          >
            Ajouter
          </button>
        </>
      }
    >
      <div className="space-y-4">
        <label className="block">
          <span className="mb-2 block text-sm font-medium text-slate-300">
            Contenu
          </span>
          <textarea
            className="textarea"
            value={content}
            onChange={(event) => setContent(event.target.value)}
            placeholder="Saisissez la note de suivi."
          />
        </label>
        <label className="flex items-center gap-3 rounded-2xl border border-stroke bg-shell/60 px-4 py-3 text-sm text-slate-300">
          <input
            type="checkbox"
            checked={isInternal}
            onChange={(event) => setIsInternal(event.target.checked)}
          />
          Marquer comme note interne
        </label>
      </div>
    </Modal>
  );
}

function DisputeReverseDialog(props: {
  open: boolean;
  isPending: boolean;
  onClose: () => void;
  onConfirm: (reason: string) => Promise<unknown>;
}) {
  const [reason, setReason] = useState("");

  useEffect(() => {
    if (!props.open) setReason("");
  }, [props.open]);

  return (
    <Modal
      open={props.open}
      title="Exécuter un reversal"
      description="Réservé aux administrateurs. Cette opération crée une trace et clôture le dossier en reversé."
      onClose={props.onClose}
      footer={
        <>
          <button className="button-secondary" disabled={props.isPending} onClick={props.onClose}>
            Annuler
          </button>
          <button
            className="button-primary"
            disabled={props.isPending || reason.trim().length < 5}
            onClick={async () => {
              await props.onConfirm(reason.trim());
              setReason("");
            }}
          >
            Lancer le reversal
          </button>
        </>
      }
    >
      <label className="block">
        <span className="mb-2 block text-sm font-medium text-slate-300">
          Motif détaillé
        </span>
        <textarea
          className="textarea"
          value={reason}
          onChange={(event) => setReason(event.target.value)}
          placeholder="Expliquez précisément pourquoi la transaction doit être reversée."
        />
      </label>
    </Modal>
  );
}

function statusLabel(status?: string | null) {
  switch ((status ?? "").trim()) {
    case "investigating":
      return "En cours";
    case "resolved":
      return "Résolu";
    case "rejected":
      return "Rejeté";
    case "reversed":
      return "Reversé";
    default:
      return "Ouvert";
  }
}

function statusTone(status?: string | null) {
  switch ((status ?? "").trim()) {
    case "resolved":
    case "reversed":
      return "success" as const;
    case "investigating":
      return "warning" as const;
    case "rejected":
      return "danger" as const;
    default:
      return "info" as const;
  }
}

function typeLabel(type?: string | null) {
  switch ((type ?? "").trim()) {
    case "wrong_recipient":
      return "Mauvais destinataire";
    case "cash_not_received":
      return "Cash non reçu";
    case "merchant_dispute":
      return "Litige marchand";
    case "double_attempt":
      return "Double tentative";
    default:
      return "Autre";
  }
}
