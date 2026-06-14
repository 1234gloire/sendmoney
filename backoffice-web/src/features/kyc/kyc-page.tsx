import { useEffect, useMemo, useState } from "react";
import { useMutation, useQuery } from "@tanstack/react-query";
import { useSearchParams } from "react-router-dom";
import { callRpc } from "../../lib/rpc";
import { queryClient } from "../../lib/query-client";
import { supabase } from "../../lib/supabase";
import type { KycEntry, PagedResponse } from "../../lib/types";
import { formatDateTime, parseError, readPageParam, readSearchParam, withUpdatedSearchParams } from "../../lib/utils";
import { ActionError, Badge, DataCell, DataRow, DataTable, EmptyState, Modal, PaginationControls, Panel, QueryState, TableShell } from "../../components/ui";

export function KycPage() {
  const [searchParams, setSearchParams] = useSearchParams();
  const [actionError, setActionError] = useState<string | null>(null);
  const [approveTarget, setApproveTarget] = useState<KycEntry | null>(null);
  const [rejectTarget, setRejectTarget] = useState<KycEntry | null>(null);
  const status = searchParams.get("status") ?? "pending";
  const page = readPageParam(searchParams);

  const params = useMemo(
    () => ({
      p_page: page,
      p_limit: 30,
      ...(status !== "all" ? { p_status: status } : {}),
    }),
    [page, status],
  );

  const query = useQuery({
    queryKey: ["kyc", params],
    queryFn: () => callRpc<PagedResponse<KycEntry>>("admin_list_kyc_documents", params),
  });

  const mutation = useMutation({
    mutationFn: (payload: {
      docId: string;
      action: "approve" | "reject";
      newTier?: string;
      reason?: string;
    }) =>
      callRpc("admin_review_kyc_document", {
        p_doc_id: payload.docId,
        p_action: payload.action,
        ...(payload.newTier ? { p_new_tier: payload.newTier } : {}),
        ...(payload.reason ? { p_reason: payload.reason } : {}),
      }),
    onSuccess: async () => {
      setActionError(null);
      setApproveTarget(null);
      setRejectTarget(null);
      await queryClient.invalidateQueries({ queryKey: ["kyc"] });
    },
    onError: (error) => setActionError(parseError(error)),
  });

  async function openFile(item: KycEntry) {
    try {
      const { data, error } = await supabase.storage
        .from("kyc-documents")
        .createSignedUrl(item.file_path, 60);

      if (error || !data?.signedUrl) {
        throw new Error(error?.message ?? "Impossible de générer l'URL du document.");
      }

      window.open(data.signedUrl, "_blank", "noopener,noreferrer");
    } catch (error) {
      window.alert(parseError(error));
    }
  }

  const items = query.data?.data ?? [];
  const total = query.data?.total ?? 0;
  const limit = query.data?.limit ?? 30;

  function updateFilters(updates: Record<string, string | null>) {
    setSearchParams(withUpdatedSearchParams(searchParams, updates, { resetPage: true }));
  }

  return (
    <Panel
      title="KYC / Documents"
      subtitle="Revue manuelle des pièces, validation et rejet motivé."
      actions={
        <select
            className="field w-44"
            value={status}
            onChange={(event) => updateFilters({ status: event.target.value })}
          >
            <option value="pending">En attente</option>
            <option value="approved">Approuvés</option>
            <option value="rejected">Rejetés</option>
            <option value="all">Tous</option>
          </select>
      }
    >
      <ActionError message={actionError} />
      <QueryState
        isLoading={query.isLoading || mutation.isPending}
        error={query.error?.message ?? null}
      />
      {!query.isLoading && !query.error && items.length === 0 && (
        <EmptyState title="Aucun document" message="Aucun dossier KYC pour ce filtre." />
      )}
      {items.length > 0 && (
        <>
          <TableShell>
            <DataTable headers={["Utilisateur", "Document", "Statut", "Revu par", "Créé", "Actions"]}>
              {items.map((item) => {
                const rejectionReason = item.metadata?.rejection_reason as string | undefined;

                return (
                  <DataRow key={item.id}>
                    <DataCell>
                      <div className="font-semibold text-white">{item.user_full_name}</div>
                      <div className="mt-1 text-slate-300">{item.user_phone}</div>
                      <div className="mt-1 text-xs text-slate-500">Tier actuel {item.current_kyc_tier}</div>
                    </DataCell>
                    <DataCell>
                      <div>{item.document_type}</div>
                      <div className="mt-1 text-xs text-slate-500">
                        {item.document_number || "Sans numéro"}
                      </div>
                      {rejectionReason && (
                        <div className="mt-2 text-xs text-rose-300">
                          Rejet: {rejectionReason}
                        </div>
                      )}
                    </DataCell>
                    <DataCell>
                      <Badge tone={item.status === "approved" ? "success" : item.status === "pending" ? "warning" : "danger"}>
                        {item.status}
                      </Badge>
                    </DataCell>
                    <DataCell>{item.reviewed_by_name || "—"}</DataCell>
                    <DataCell>{formatDateTime(item.created_at)}</DataCell>
                    <DataCell className="min-w-64">
                      <div className="flex flex-wrap gap-2">
                        <button className="button-secondary" onClick={() => void openFile(item)}>Ouvrir</button>
                        {item.status === "pending" && (
                          <>
                            <button
                              className="button-primary"
                              onClick={() => {
                                setActionError(null);
                                setApproveTarget(item);
                              }}
                            >
                              Approuver
                            </button>
                            <button
                              className="button-secondary"
                              onClick={() => {
                                setActionError(null);
                                setRejectTarget(item);
                              }}
                            >
                              Rejeter
                            </button>
                          </>
                        )}
                      </div>
                    </DataCell>
                  </DataRow>
                );
              })}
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

      <KycApproveDialog
        target={approveTarget}
        isPending={mutation.isPending}
        onClose={() => setApproveTarget(null)}
        onConfirm={async (newTier) => {
          if (!approveTarget) return;
          await mutation.mutateAsync({
            docId: approveTarget.id,
            action: "approve",
            newTier,
          });
        }}
      />

      <KycRejectDialog
        target={rejectTarget}
        isPending={mutation.isPending}
        onClose={() => setRejectTarget(null)}
        onConfirm={async (reason) => {
          if (!rejectTarget) return;
          await mutation.mutateAsync({
            docId: rejectTarget.id,
            action: "reject",
            reason,
          });
        }}
      />
    </Panel>
  );
}

function KycApproveDialog(props: {
  target: KycEntry | null;
  isPending: boolean;
  onClose: () => void;
  onConfirm: (newTier?: string) => Promise<unknown>;
}) {
  const [newTier, setNewTier] = useState("");

  useEffect(() => {
    if (!props.target) setNewTier("");
  }, [props.target]);

  return (
    <Modal
      open={Boolean(props.target)}
      title="Approuver le document KYC"
      description="Tu peux laisser le tier inchangé ou promouvoir le compte."
      onClose={props.onClose}
      footer={
        <>
          <button className="button-secondary" disabled={props.isPending} onClick={props.onClose}>
            Annuler
          </button>
          <button
            className="button-primary"
            disabled={props.isPending}
            onClick={async () => {
              await props.onConfirm(newTier.trim() || undefined);
              setNewTier("");
            }}
          >
            Approuver
          </button>
        </>
      }
    >
      <div className="space-y-4">
        {props.target && (
          <div className="rounded-2xl border border-stroke bg-shell/60 p-4 text-sm text-slate-300">
            <div className="font-semibold text-white">{props.target.user_full_name}</div>
            <div className="mt-1">{props.target.document_type}</div>
            <div className="mt-1 text-xs text-slate-500">
              Tier actuel {props.target.current_kyc_tier}
            </div>
          </div>
        )}
        <label className="block">
          <span className="mb-2 block text-sm font-medium text-slate-300">
            Nouveau tier optionnel
          </span>
          <select
            className="field"
            value={newTier}
            onChange={(event) => setNewTier(event.target.value)}
          >
            <option value="">Aucun changement</option>
            <option value="tier2">Tier 2</option>
            <option value="tier3">Tier 3</option>
          </select>
        </label>
      </div>
    </Modal>
  );
}

function KycRejectDialog(props: {
  target: KycEntry | null;
  isPending: boolean;
  onClose: () => void;
  onConfirm: (reason: string) => Promise<unknown>;
}) {
  const [reason, setReason] = useState("");

  useEffect(() => {
    if (!props.target) setReason("");
  }, [props.target]);

  return (
    <Modal
      open={Boolean(props.target)}
      title="Rejeter le document KYC"
      description="Le motif sera visible dans l’historique de revue."
      onClose={props.onClose}
      footer={
        <>
          <button className="button-secondary" disabled={props.isPending} onClick={props.onClose}>
            Annuler
          </button>
          <button
            className="button-primary"
            disabled={props.isPending || reason.trim().length < 3}
            onClick={async () => {
              await props.onConfirm(reason.trim());
              setReason("");
            }}
          >
            Rejeter
          </button>
        </>
      }
    >
      <div className="space-y-4">
        {props.target && (
          <div className="rounded-2xl border border-stroke bg-shell/60 p-4 text-sm text-slate-300">
            <div className="font-semibold text-white">{props.target.user_full_name}</div>
            <div className="mt-1">{props.target.document_type}</div>
          </div>
        )}
        <label className="block">
          <span className="mb-2 block text-sm font-medium text-slate-300">
            Motif du rejet
          </span>
          <textarea
            className="textarea"
            value={reason}
            onChange={(event) => setReason(event.target.value)}
            placeholder="Expliquez pourquoi le document est refusé."
          />
        </label>
      </div>
    </Modal>
  );
}
