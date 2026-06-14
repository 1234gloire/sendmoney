import { useEffect, useMemo, useState } from "react";
import { useMutation, useQuery } from "@tanstack/react-query";
import { useSearchParams } from "react-router-dom";
import { callRpc } from "../../lib/rpc";
import { queryClient } from "../../lib/query-client";
import type { AgentEntry, PagedResponse } from "../../lib/types";
import { formatDateTime, formatMoney, parseError, readPageParam, readSearchParam, withUpdatedSearchParams } from "../../lib/utils";
import { ActionError, Badge, DataCell, DataRow, DataTable, EmptyState, Modal, PaginationControls, Panel, QueryState, TableShell } from "../../components/ui";

export function AgentsPage() {
  const [searchParams, setSearchParams] = useSearchParams();
  const [actionError, setActionError] = useState<string | null>(null);
  const [statusTarget, setStatusTarget] = useState<{
    agent: AgentEntry;
    nextStatus: string;
    isActive: boolean;
  } | null>(null);
  const [commissionTarget, setCommissionTarget] = useState<AgentEntry | null>(null);
  const status = readSearchParam(searchParams, "status");
  const active = readSearchParam(searchParams, "active");
  const page = readPageParam(searchParams);

  const params = useMemo(
    () => ({
      p_page: page,
      p_limit: 30,
      ...(status ? { p_status: status } : {}),
      ...(active ? { p_is_active: active === "true" } : {}),
    }),
    [active, page, status],
  );

  const query = useQuery({
    queryKey: ["agents", params],
    queryFn: () => callRpc<PagedResponse<AgentEntry>>("admin_list_agents", params),
  });

  const mutation = useMutation({
    mutationFn: (payload: {
      agentId: string;
      status: string;
      isActive: boolean;
      reason: string;
    }) =>
      callRpc("admin_update_agent_status", {
        p_agent_id: payload.agentId,
        p_status: payload.status,
        p_is_active: payload.isActive,
        p_reason: payload.reason,
      }),
    onSuccess: async () => {
      setActionError(null);
      setStatusTarget(null);
      await queryClient.invalidateQueries({ queryKey: ["agents"] });
    },
    onError: (error) => setActionError(parseError(error)),
  });

  const commissionMutation = useMutation({
    mutationFn: (payload: { agentId: string; rate: number; reason: string }) =>
      callRpc("admin_update_agent_commission", {
        p_agent_id: payload.agentId,
        p_commission_rate: payload.rate,
        p_reason: payload.reason,
      }),
    onSuccess: async () => {
      setActionError(null);
      setCommissionTarget(null);
      await queryClient.invalidateQueries({ queryKey: ["agents"] });
    },
    onError: (error) => setActionError(parseError(error)),
  });

  const items = query.data?.data ?? [];
  const total = query.data?.total ?? 0;
  const limit = query.data?.limit ?? 30;

  function updateFilters(updates: Record<string, string | null>) {
    setSearchParams(withUpdatedSearchParams(searchParams, updates, { resetPage: true }));
  }

  return (
    <Panel
      title="Agents"
      subtitle="Validation terrain, statut KYC, caisse et commission."
      actions={
        <div className="flex gap-2">
          <select
            className="field w-40"
            value={status}
            onChange={(event) => updateFilters({ status: event.target.value || null })}
          >
            <option value="">Tous statuts</option>
            <option value="pending">En attente</option>
            <option value="approved">Approuvé</option>
            <option value="rejected">Rejeté</option>
          </select>
          <select
            className="field w-36"
            value={active}
            onChange={(event) => updateFilters({ active: event.target.value || null })}
          >
            <option value="">Toute activité</option>
            <option value="true">Actifs</option>
            <option value="false">Inactifs</option>
          </select>
        </div>
      }
    >
      <ActionError message={actionError} />
      <QueryState
        isLoading={query.isLoading || mutation.isPending || commissionMutation.isPending}
        error={
          query.error?.message ??
          null
        }
      />
      {!query.isLoading && !query.error && items.length === 0 && (
        <EmptyState title="Aucun agent" message="Aucun agent ne correspond aux filtres actuels." />
      )}
      {items.length > 0 && (
        <>
          <TableShell>
            <DataTable headers={["Agent", "Statuts", "Caisse", "Commission", "Créé", "Actions"]}>
              {items.map((item) => (
                <DataRow key={item.id}>
                  <DataCell>
                    <div className="font-semibold text-white">{item.shop_name || item.full_name}</div>
                    <div className="mt-1 text-slate-300">{item.full_name}</div>
                    <div className="mt-1 text-xs text-slate-500">{item.phone || "—"}</div>
                  </DataCell>
                  <DataCell>
                    <div className="flex flex-wrap gap-2">
                      <Badge tone={item.status === "approved" ? "success" : item.status === "pending" ? "warning" : "danger"}>
                        {item.status}
                      </Badge>
                      <Badge tone={item.kyc_status === "approved" ? "success" : item.kyc_status === "pending" ? "warning" : "neutral"}>
                        KYC {item.kyc_status ?? "non soumis"}
                      </Badge>
                      {!item.is_active && <Badge tone="danger">inactive</Badge>}
                    </div>
                  </DataCell>
                  <DataCell>{formatMoney(item.balance ?? 0)}</DataCell>
                  <DataCell>
                    <div>{formatMoney(item.commission_balance ?? 0)}</div>
                    <div className="mt-1 text-xs text-slate-500">
                      Taux {item.commission_rate ?? 0.5}%
                    </div>
                  </DataCell>
                  <DataCell>{formatDateTime(item.created_at)}</DataCell>
                  <DataCell className="min-w-64">
                    <div className="flex flex-wrap gap-2">
                      {item.status === "pending" && (
                        <>
                          <button
                            className="button-primary"
                            onClick={() => {
                              setActionError(null);
                              setStatusTarget({
                                agent: item,
                                nextStatus: "approved",
                                isActive: true,
                              });
                            }}
                          >
                            Approuver
                          </button>
                          <button
                            className="button-secondary"
                            onClick={() => {
                              setActionError(null);
                              setStatusTarget({
                                agent: item,
                                nextStatus: "rejected",
                                isActive: false,
                              });
                            }}
                          >
                            Rejeter
                          </button>
                        </>
                      )}
                      {item.status === "approved" && (
                        <button
                          className="button-secondary"
                          onClick={() => {
                            setActionError(null);
                            setStatusTarget({
                              agent: item,
                              nextStatus: "approved",
                              isActive: false,
                            });
                          }}
                        >
                          Désactiver
                        </button>
                      )}
                      {!item.is_active && item.status === "approved" && (
                        <button
                          className="button-primary"
                          onClick={() => {
                            setActionError(null);
                            setStatusTarget({
                              agent: item,
                              nextStatus: "approved",
                              isActive: true,
                            });
                          }}
                        >
                          Réactiver
                        </button>
                      )}
                      <button
                        className="button-secondary"
                        onClick={() => {
                          setActionError(null);
                          setCommissionTarget(item);
                        }}
                      >
                        Commission
                      </button>
                    </div>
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

      <AgentStatusDialog
        target={statusTarget}
        isPending={mutation.isPending}
        onClose={() => setStatusTarget(null)}
        onConfirm={async (reason) => {
          if (!statusTarget) return;
          await mutation.mutateAsync({
            agentId: statusTarget.agent.id,
            status: statusTarget.nextStatus,
            isActive: statusTarget.isActive,
            reason,
          });
        }}
      />

      <AgentCommissionDialog
        target={commissionTarget}
        isPending={commissionMutation.isPending}
        onClose={() => setCommissionTarget(null)}
        onConfirm={async (rate, reason) => {
          if (!commissionTarget) return;
          await commissionMutation.mutateAsync({
            agentId: commissionTarget.id,
            rate,
            reason,
          });
        }}
      />
    </Panel>
  );
}

function AgentStatusDialog(props: {
  target: {
    agent: AgentEntry;
    nextStatus: string;
    isActive: boolean;
  } | null;
  isPending: boolean;
  onClose: () => void;
  onConfirm: (reason: string) => Promise<unknown>;
}) {
  const [reason, setReason] = useState("");

  useEffect(() => {
    if (!props.target) setReason("");
  }, [props.target]);

  const title = props.target
    ? props.target.nextStatus === "approved" && props.target.isActive
      ? "Activer ou approuver l’agent"
      : props.target.nextStatus === "rejected"
        ? "Rejeter l’agent"
        : "Désactiver l’agent"
    : "Mettre à jour l’agent";

  return (
    <Modal
      open={Boolean(props.target)}
      title={title}
      description="Chaque changement de statut doit être motivé pour l’audit."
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
            Confirmer
          </button>
        </>
      }
    >
      <div className="space-y-4">
        {props.target && (
          <div className="rounded-2xl border border-stroke bg-shell/60 p-4 text-sm text-slate-300">
            <div className="font-semibold text-white">
              {props.target.agent.shop_name || props.target.agent.full_name}
            </div>
            <div className="mt-1">{props.target.agent.full_name}</div>
            <div className="mt-1 text-xs text-slate-500">{props.target.agent.phone}</div>
          </div>
        )}
        <label className="block">
          <span className="mb-2 block text-sm font-medium text-slate-300">
            Motif
          </span>
          <textarea
            className="textarea"
            value={reason}
            onChange={(event) => setReason(event.target.value)}
            placeholder="Précisez la décision admin."
          />
        </label>
      </div>
    </Modal>
  );
}

function AgentCommissionDialog(props: {
  target: AgentEntry | null;
  isPending: boolean;
  onClose: () => void;
  onConfirm: (rate: number, reason: string) => Promise<unknown>;
}) {
  const [rate, setRate] = useState("");
  const [reason, setReason] = useState("");

  useEffect(() => {
    if (props.target) {
      setRate(String(props.target.commission_rate ?? 0.5));
      setReason("");
    } else {
      setRate("");
      setReason("");
    }
  }, [props.target]);

  const parsedRate = Number(rate.replace(",", "."));
  const canSubmit =
    Number.isFinite(parsedRate) && parsedRate >= 0 && reason.trim().length >= 3;

  return (
    <Modal
      open={Boolean(props.target)}
      title="Mettre à jour la commission agent"
      description="Le taux s’applique aux opérations futures de l’agent."
      onClose={props.onClose}
      footer={
        <>
          <button className="button-secondary" disabled={props.isPending} onClick={props.onClose}>
            Annuler
          </button>
          <button
            className="button-primary"
            disabled={props.isPending || !canSubmit}
            onClick={async () => {
              await props.onConfirm(parsedRate, reason.trim());
            }}
          >
            Mettre à jour
          </button>
        </>
      }
    >
      <div className="space-y-4">
        {props.target && (
          <div className="rounded-2xl border border-stroke bg-shell/60 p-4 text-sm text-slate-300">
            <div className="font-semibold text-white">
              {props.target.shop_name || props.target.full_name}
            </div>
            <div className="mt-1 text-xs text-slate-500">
              Taux actuel {props.target.commission_rate ?? 0.5}%
            </div>
          </div>
        )}
        <label className="block">
          <span className="mb-2 block text-sm font-medium text-slate-300">
            Nouveau taux (%)
          </span>
          <input
            className="field"
            value={rate}
            onChange={(event) => setRate(event.target.value)}
            placeholder="0.5"
          />
        </label>
        <label className="block">
          <span className="mb-2 block text-sm font-medium text-slate-300">
            Motif
          </span>
          <textarea
            className="textarea"
            value={reason}
            onChange={(event) => setReason(event.target.value)}
            placeholder="Expliquez pourquoi ce taux change."
          />
        </label>
      </div>
    </Modal>
  );
}
