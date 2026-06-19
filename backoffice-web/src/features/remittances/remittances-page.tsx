import { useMemo, useState } from "react";
import { useMutation, useQuery } from "@tanstack/react-query";
import { useSearchParams } from "react-router-dom";
import { callRpc } from "../../lib/rpc";
import { queryClient } from "../../lib/query-client";
import type {
  PagedResponse,
  RemittanceEntry,
  RemittanceEvent,
} from "../../lib/types";
import {
  formatDateTime,
  formatMoney,
  parseError,
  readPageParam,
  readSearchParam,
  withUpdatedSearchParams,
} from "../../lib/utils";
import {
  ActionError,
  Badge,
  DataCell,
  DataRow,
  DataTable,
  DetailCard,
  DetailGrid,
  DetailItem,
  EmptyState,
  Modal,
  PaginationControls,
  Panel,
  QueryState,
  TableShell,
} from "../../components/ui";

type Tone = "success" | "warning" | "danger" | "neutral";

export function remittanceStatusTone(status: string): Tone {
  switch (status) {
    case "completed":
      return "success";
    case "refund_pending":
    case "refunded":
    case "collecting":
    case "collected":
    case "disbursing":
      return "warning";
    case "failed":
    case "cancelled":
      return "danger";
    default:
      return "neutral";
  }
}

export function remittanceStatusLabel(status: string): string {
  switch (status) {
    case "completed":
      return "Reçu";
    case "collecting":
      return "Collecte en cours";
    case "collected":
    case "disbursing":
      return "Décaissement en cours";
    case "refund_pending":
      return "Remboursement en cours";
    case "refunded":
      return "Remboursé";
    case "failed":
      return "Échoué";
    case "cancelled":
      return "Annulé";
    default:
      return status;
  }
}

export function remittanceRecipientName(item: RemittanceEntry): string {
  const name = [item.recipient_first_name, item.recipient_last_name]
    .filter((v) => v && v.trim().length > 0)
    .join(" ");
  return name || item.recipient_phone || "—";
}

function eventSourceLabel(source: string): string {
  switch (source) {
    case "client":
      return "Client";
    case "edge":
      return "Edge Function";
    case "webhook":
      return "Webhook";
    case "system":
      return "Système";
    case "backoffice":
      return "Backoffice";
    default:
      return source;
  }
}

function eventDetailSummary(event: RemittanceEvent): string {
  const detail = event.detail;
  if (!detail || typeof detail !== "object") return "—";
  const values = detail as Record<string, unknown>;

  if (event.source === "backoffice") {
    if (values.action === "open_case") {
      return [
        "Dossier opérationnel ouvert",
        values.reason ? `motif: ${String(values.reason)}` : null,
        values.priority ? `priorité: ${String(values.priority)}` : null,
        values.description ? `note: ${String(values.description)}` : null,
      ]
        .filter(Boolean)
        .join(" · ");
    }

    if (values.action === "update_case") {
      const caseStatus = String(values.case_status ?? "");
      const label =
        caseStatus === "resolved"
          ? "Dossier clôturé (résolu)"
          : caseStatus === "investigating"
            ? "Dossier en investigation"
            : "Dossier rouvert";
      return [
        label,
        values.resolution_note ? `note: ${String(values.resolution_note)}` : null,
      ]
        .filter(Boolean)
        .join(" · ");
    }

    const note = values.note;
    return typeof note === "string" && note.trim().length > 0
      ? note
      : "Intervention support enregistrée";
  }

  return compactJson(detail);
}

function compactJson(value: unknown): string {
  if (!value || typeof value !== "object") return "—";
  const entries = Object.entries(value as Record<string, unknown>).filter(
    ([, entryValue]) => entryValue !== null && entryValue !== undefined && entryValue !== "",
  );
  if (entries.length === 0) return "—";
  return entries
    .map(([key, entryValue]) => `${key}: ${String(entryValue)}`)
    .join(" · ");
}

export function RemittancesPage() {
  const [searchParams, setSearchParams] = useSearchParams();
  const [selected, setSelected] = useState<RemittanceEntry | null>(null);

  const status = readSearchParam(searchParams, "status");
  const corridor = readSearchParam(searchParams, "corridor");
  const page = readPageParam(searchParams);

  const params = useMemo(
    () => ({
      p_page: page,
      p_limit: 30,
      ...(status ? { p_status: status } : {}),
      ...(corridor ? { p_corridor: corridor } : {}),
    }),
    [page, status, corridor],
  );

  const query = useQuery({
    queryKey: ["remittances", params],
    queryFn: () =>
      callRpc<PagedResponse<RemittanceEntry>>("support_list_remittances", params),
  });

  const items = query.data?.data ?? [];
  const total = query.data?.total ?? 0;
  const limit = query.data?.limit ?? 30;

  function updateFilters(updates: Record<string, string | null>) {
    setSearchParams(withUpdatedSearchParams(searchParams, updates, { resetPage: true }));
  }

  return (
    <Panel
      title="Transferts internationaux"
      subtitle="Suivi des envois transfrontaliers (collecte, décaissement, remboursements)."
      actions={
        <div className="flex flex-wrap gap-2">
          <select
            className="field w-44"
            value={corridor}
            onChange={(event) => updateFilters({ corridor: event.target.value || null })}
          >
            <option value="">Tous corridors</option>
            <option value="SEN-COG">Sénégal → Congo</option>
            <option value="COG-SEN">Congo → Sénégal</option>
          </select>
          <select
            className="field w-48"
            value={status}
            onChange={(event) => updateFilters({ status: event.target.value || null })}
          >
            <option value="">Tous statuts</option>
            <option value="completed">Reçu</option>
            <option value="collecting">Collecte en cours</option>
            <option value="disbursing">Décaissement en cours</option>
            <option value="refund_pending">Remboursement en cours</option>
            <option value="refunded">Remboursé</option>
            <option value="failed">Échoué</option>
          </select>
        </div>
      }
    >
      <QueryState isLoading={query.isLoading} error={query.error?.message} />
      {!query.isLoading && !query.error && items.length === 0 && (
        <EmptyState
          title="Aucun transfert"
          message="Aucun transfert international avec les filtres actuels."
        />
      )}
      {items.length > 0 && (
        <>
          <TableShell>
            <DataTable
              headers={[
                "Référence",
                "Corridor",
                "Statut",
                "Envoyé",
                "Reçu",
                "Expéditeur",
                "Bénéficiaire",
                "Date",
                "Détail",
              ]}
            >
              {items.map((item) => (
                <DataRow key={item.id}>
                  <DataCell>
                    <div className="font-semibold text-white">
                      {item.reference || "—"}
                    </div>
                    <div className="mt-1 text-xs text-slate-500">{item.id}</div>
                  </DataCell>
                  <DataCell>
                    {item.send_country} → {item.receive_country}
                  </DataCell>
                  <DataCell>
                    <Badge tone={remittanceStatusTone(item.status)}>
                      {remittanceStatusLabel(item.status)}
                    </Badge>
                  </DataCell>
                  <DataCell>
                    {formatMoney(item.total_charged ?? 0)} {item.send_currency}
                  </DataCell>
                  <DataCell>
                    {formatMoney(item.receive_amount ?? 0)} {item.receive_currency}
                  </DataCell>
                  <DataCell>{item.sender_name || item.sender_phone || "—"}</DataCell>
                  <DataCell>{remittanceRecipientName(item)}</DataCell>
                  <DataCell>{formatDateTime(item.created_at)}</DataCell>
                  <DataCell className="w-32">
                    <button
                      className="button-secondary w-full"
                      onClick={() => setSelected(item)}
                    >
                      Ouvrir
                    </button>
                  </DataCell>
                </DataRow>
              ))}
            </DataTable>
          </TableShell>
          <PaginationControls
            page={page}
            total={total}
            limit={limit}
            onPageChange={(nextPage) =>
              setSearchParams(withUpdatedSearchParams(searchParams, { page: nextPage }))
            }
          />
        </>
      )}

      <RemittanceDetailModal item={selected} onClose={() => setSelected(null)} />
    </Panel>
  );
}

export function RemittanceDetailModal(props: {
  item: RemittanceEntry | null;
  onClose: () => void;
}) {
  const item = props.item;
  const [note, setNote] = useState("");
  const [caseReason, setCaseReason] = useState("operator_followup");
  const [casePriority, setCasePriority] = useState("normal");
  const [caseDescription, setCaseDescription] = useState("");
  const [resolutionNote, setResolutionNote] = useState("");
  const [actionError, setActionError] = useState<string | null>(null);
  const eventsQuery = useQuery({
    queryKey: ["remittance-events", item?.id],
    enabled: Boolean(item?.id),
    queryFn: () =>
      callRpc<RemittanceEvent[]>("support_list_remittance_events", {
        p_remittance_id: item?.id,
      }),
  });
  const events = eventsQuery.data ?? [];
  const noteMutation = useMutation({
    mutationFn: (payload: { remittanceId: string; note: string }) =>
      callRpc("support_add_remittance_note", {
        p_remittance_id: payload.remittanceId,
        p_note: payload.note,
        p_action: "support_note",
      }),
    onSuccess: async () => {
      setNote("");
      setActionError(null);
      await Promise.all([
        queryClient.invalidateQueries({ queryKey: ["remittance-events", item?.id] }),
        queryClient.invalidateQueries({ queryKey: ["remittances"] }),
        queryClient.invalidateQueries({ queryKey: ["remittance-action-items"] }),
      ]);
    },
    onError: (error) => setActionError(parseError(error)),
  });
  const caseMutation = useMutation({
    mutationFn: (payload: {
      remittanceId: string;
      reason: string;
      priority: string;
      description: string;
    }) =>
      callRpc("support_open_remittance_case", {
        p_remittance_id: payload.remittanceId,
        p_reason: payload.reason,
        p_priority: payload.priority,
        ...(payload.description.trim()
          ? { p_description: payload.description.trim() }
          : {}),
      }),
    onSuccess: async () => {
      setCaseDescription("");
      setActionError(null);
      await Promise.all([
        queryClient.invalidateQueries({ queryKey: ["remittance-events", item?.id] }),
        queryClient.invalidateQueries({ queryKey: ["remittances"] }),
        queryClient.invalidateQueries({ queryKey: ["remittance-action-items"] }),
      ]);
    },
    onError: (error) => setActionError(parseError(error)),
  });
  const caseStatusMutation = useMutation({
    mutationFn: (payload: {
      caseId: string;
      status: "investigating" | "resolved";
      resolutionNote: string;
    }) =>
      callRpc("support_update_remittance_case", {
        p_case_id: payload.caseId,
        p_status: payload.status,
        ...(payload.resolutionNote.trim()
          ? { p_resolution_note: payload.resolutionNote.trim() }
          : {}),
      }),
    onSuccess: async () => {
      setResolutionNote("");
      setActionError(null);
      await Promise.all([
        queryClient.invalidateQueries({ queryKey: ["remittance-events", item?.id] }),
        queryClient.invalidateQueries({ queryKey: ["remittances"] }),
        queryClient.invalidateQueries({ queryKey: ["remittance-action-items"] }),
      ]);
    },
    onError: (error) => setActionError(parseError(error)),
  });

  const canSubmitNote = Boolean(item?.id) && note.trim().length >= 3;
  const hasSupportCase = Boolean(item?.support_case_id);
  const caseStatus = item?.support_case_status ?? null;
  const isResolved = caseStatus === "resolved";

  return (
    <Modal
      open={Boolean(item)}
      title={item?.reference || "Détail du transfert"}
      description="Suivi détaillé : montants, corridor, état et références pawaPay."
      onClose={props.onClose}
    >
      {item && (
        <div className="space-y-4">
          <DetailCard title="Statut">
            <DetailGrid>
              <DetailItem label="État" value={remittanceStatusLabel(item.status)} />
              <DetailItem
                label="Corridor"
                value={`${item.send_country} → ${item.receive_country}`}
              />
              {item.failure_message && (
                <DetailItem label="Échec" value={item.failure_message} />
              )}
            </DetailGrid>
          </DetailCard>

          <DetailCard title="Montants">
            <DetailGrid>
              <DetailItem
                label="Montant envoyé"
                value={`${formatMoney(item.send_amount ?? 0)} ${item.send_currency}`}
              />
              <DetailItem
                label="Frais"
                value={`${formatMoney(item.fee_amount ?? 0)} ${item.send_currency}`}
              />
              <DetailItem
                label="Total payé"
                value={`${formatMoney(item.total_charged ?? 0)} ${item.send_currency}`}
              />
              <DetailItem
                label="Taux"
                value={`1 ${item.send_currency} = ${(item.fx_rate ?? 0).toFixed(2)} ${item.receive_currency}`}
              />
              <DetailItem
                label="Reçu par le bénéficiaire"
                value={`${formatMoney(item.receive_amount ?? 0)} ${item.receive_currency}`}
              />
            </DetailGrid>
          </DetailCard>

          <DetailCard title="Bénéficiaire">
            <DetailGrid>
              <DetailItem label="Nom" value={remittanceRecipientName(item)} />
              <DetailItem label="Téléphone" value={item.recipient_phone || "—"} />
              <DetailItem label="Opérateur" value={item.recipient_provider || "—"} />
            </DetailGrid>
          </DetailCard>

          <DetailCard title="Expéditeur & références">
            <DetailGrid>
              <DetailItem
                label="Expéditeur"
                value={item.sender_name || item.sender_phone || "—"}
              />
              <DetailItem label="Créé le" value={formatDateTime(item.created_at)} />
              {item.completed_at && (
                <DetailItem
                  label="Complété le"
                  value={formatDateTime(item.completed_at)}
                />
              )}
              <DetailItem label="pawaPay deposit" value={item.pawapay_deposit_id || "—"} />
              <DetailItem
                label="pawaPay remittance"
                value={item.pawapay_remittance_id || "—"}
              />
            </DetailGrid>
          </DetailCard>

          <DetailCard
            title="Dossier opérationnel"
            subtitle="Créer ou mettre à jour un dossier de suivi remittance sans changer le statut financier."
          >
            <div className="space-y-3">
              <ActionError message={actionError} />
              {hasSupportCase && (
                <div className="flex flex-wrap items-center gap-2 text-sm text-slate-300">
                  <Badge tone="info">
                    Dossier {item.support_case_status ?? "ouvert"}
                  </Badge>
                  {item.support_case_priority && (
                    <span className="text-slate-500">
                      Priorité {item.support_case_priority}
                    </span>
                  )}
                </div>
              )}
              <div className="grid gap-3 sm:grid-cols-2">
                <select
                  className="field"
                  value={caseReason}
                  onChange={(event) => setCaseReason(event.target.value)}
                >
                  <option value="operator_followup">Suivi opérateur</option>
                  <option value="refund_followup">Suivi remboursement</option>
                  <option value="stale_transfer">Transfert bloqué</option>
                  <option value="customer_claim">Réclamation client</option>
                  <option value="other">Autre</option>
                </select>
                <select
                  className="field"
                  value={casePriority}
                  onChange={(event) => setCasePriority(event.target.value)}
                >
                  <option value="normal">Priorité normale</option>
                  <option value="high">Priorité haute</option>
                  <option value="critical">Critique</option>
                  <option value="low">Faible</option>
                </select>
              </div>
              <textarea
                className="field min-h-24 w-full resize-y"
                value={caseDescription}
                onChange={(event) => setCaseDescription(event.target.value)}
                placeholder="Contexte du dossier : opérateur contacté, réponse attendue, client concerné..."
              />
              <div className="flex justify-end">
                <button
                  className="button-secondary"
                  disabled={!item?.id || caseMutation.isPending}
                  onClick={() => {
                    if (!item?.id) return;
                    caseMutation.mutate({
                      remittanceId: item.id,
                      reason: caseReason,
                      priority: casePriority,
                      description: caseDescription,
                    });
                  }}
                >
                  {caseMutation.isPending
                    ? "Ouverture..."
                    : hasSupportCase
                      ? "Mettre à jour le dossier"
                      : "Ouvrir un dossier"}
                </button>
              </div>

              {hasSupportCase && (
                <div className="space-y-3 border-t border-stroke pt-3">
                  <p className="text-sm font-medium text-slate-300">
                    Cycle de vie du dossier
                  </p>
                  {isResolved ? (
                    <p className="text-sm text-slate-400">
                      Dossier clôturé. Rouvrez-le en mettant à jour le dossier
                      ci-dessus si nécessaire.
                    </p>
                  ) : (
                    <>
                      <textarea
                        className="field min-h-20 w-full resize-y"
                        value={resolutionNote}
                        onChange={(event) => setResolutionNote(event.target.value)}
                        placeholder="Note de résolution (obligatoire pour clôturer)."
                      />
                      <div className="flex flex-wrap justify-end gap-2">
                        {caseStatus !== "investigating" && (
                          <button
                            className="button-secondary"
                            disabled={
                              !item?.support_case_id || caseStatusMutation.isPending
                            }
                            onClick={() => {
                              if (!item?.support_case_id) return;
                              caseStatusMutation.mutate({
                                caseId: item.support_case_id,
                                status: "investigating",
                                resolutionNote: "",
                              });
                            }}
                          >
                            Marquer en investigation
                          </button>
                        )}
                        <button
                          className="button-primary"
                          disabled={
                            !item?.support_case_id ||
                            caseStatusMutation.isPending ||
                            resolutionNote.trim().length < 3
                          }
                          onClick={() => {
                            if (!item?.support_case_id) return;
                            caseStatusMutation.mutate({
                              caseId: item.support_case_id,
                              status: "resolved",
                              resolutionNote,
                            });
                          }}
                        >
                          {caseStatusMutation.isPending
                            ? "Traitement..."
                            : "Clôturer (résolu)"}
                        </button>
                      </div>
                    </>
                  )}
                </div>
              )}
            </div>
          </DetailCard>

          <DetailCard
            title="Intervention support"
            subtitle="Ajouter une note opérationnelle sans modifier le statut financier."
          >
            <div className="space-y-3">
              <textarea
                className="field min-h-28 w-full resize-y"
                value={note}
                onChange={(event) => setNote(event.target.value)}
                placeholder="Ex: Remboursement vérifié côté pawaPay, suivi avec support opérateur..."
              />
              <div className="flex justify-end">
                <button
                  className="button-primary"
                  disabled={!canSubmitNote || noteMutation.isPending}
                  onClick={() => {
                    if (!item?.id || !canSubmitNote) return;
                    noteMutation.mutate({
                      remittanceId: item.id,
                      note,
                    });
                  }}
                >
                  {noteMutation.isPending ? "Enregistrement..." : "Ajouter la note"}
                </button>
              </div>
            </div>
          </DetailCard>

          <DetailCard
            title="Timeline opérationnelle"
            subtitle="Transitions enregistrées par le client, les Edge Functions et les webhooks."
          >
            <QueryState
              isLoading={eventsQuery.isLoading}
              error={eventsQuery.error?.message}
            />
            {!eventsQuery.isLoading && !eventsQuery.error && events.length === 0 && (
              <p className="text-sm text-slate-400">
                Aucun événement enregistré pour ce transfert.
              </p>
            )}
            {events.length > 0 && (
              <div className="space-y-3">
                {events.map((event) => (
                  <div
                    key={event.id}
                    className="rounded-2xl border border-stroke bg-shell/70 p-4"
                  >
                    <div className="flex flex-wrap items-start justify-between gap-3">
                      <div>
                        <div className="flex flex-wrap items-center gap-2">
                          <Badge tone={remittanceStatusTone(event.to_status)}>
                            {remittanceStatusLabel(event.to_status)}
                          </Badge>
                          <span className="text-xs text-slate-500">
                            {event.from_status
                              ? `${remittanceStatusLabel(event.from_status)} → ${remittanceStatusLabel(event.to_status)}`
                              : `Création → ${remittanceStatusLabel(event.to_status)}`}
                          </span>
                        </div>
                        <p className="mt-2 text-sm text-slate-300">
                          {eventDetailSummary(event)}
                        </p>
                      </div>
                      <div className="text-right text-xs text-slate-500">
                        <p>{eventSourceLabel(event.source)}</p>
                        <p className="mt-1">{formatDateTime(event.created_at)}</p>
                      </div>
                    </div>
                  </div>
                ))}
              </div>
            )}
          </DetailCard>
        </div>
      )}
    </Modal>
  );
}
