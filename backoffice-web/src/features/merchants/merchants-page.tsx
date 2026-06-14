import { useEffect, useMemo, useState } from "react";
import { useMutation, useQuery } from "@tanstack/react-query";
import { useSearchParams } from "react-router-dom";
import { callRpc } from "../../lib/rpc";
import { queryClient } from "../../lib/query-client";
import type { MerchantEntry, PagedResponse } from "../../lib/types";
import { formatDateTime, formatMoney, parseError, readPageParam, readSearchParam, withUpdatedSearchParams } from "../../lib/utils";
import { ActionError, Badge, DataCell, DataRow, DataTable, EmptyState, Modal, PaginationControls, Panel, QueryState, TableShell } from "../../components/ui";

export function MerchantsPage() {
  const [searchParams, setSearchParams] = useSearchParams();
  const [actionError, setActionError] = useState<string | null>(null);
  const [statusTarget, setStatusTarget] = useState<{
    merchant: MerchantEntry;
    nextStatus: string;
    isActive: boolean;
  } | null>(null);
  const [commissionTarget, setCommissionTarget] = useState<MerchantEntry | null>(null);
  const search = readSearchParam(searchParams, "q");
  const status = readSearchParam(searchParams, "status");
  const active = readSearchParam(searchParams, "active");
  const page = readPageParam(searchParams);

  const params = useMemo(
    () => ({
      p_page: page,
      p_limit: 30,
      p_search: search,
      ...(status ? { p_status: status } : {}),
      ...(active ? { p_is_active: active === "true" } : {}),
    }),
    [active, page, search, status],
  );

  const query = useQuery({
    queryKey: ["merchants", params],
    queryFn: () => callRpc<PagedResponse<MerchantEntry>>("admin_list_merchants", params),
  });

  const mutation = useMutation({
    mutationFn: (payload: {
      merchantId: string;
      status: string;
      isActive: boolean;
      reason: string;
    }) =>
      callRpc("admin_update_merchant_status", {
        p_merchant_id: payload.merchantId,
        p_status: payload.status,
        p_is_active: payload.isActive,
        p_reason: payload.reason,
      }),
    onSuccess: async () => {
      setActionError(null);
      setStatusTarget(null);
      await queryClient.invalidateQueries({ queryKey: ["merchants"] });
    },
    onError: (error) => setActionError(parseError(error)),
  });

  const commissionMutation = useMutation({
    mutationFn: (payload: { merchantId: string; rate: number; reason: string }) =>
      callRpc("admin_update_merchant_commission", {
        p_merchant_id: payload.merchantId,
        p_commission_rate: payload.rate,
        p_reason: payload.reason,
      }),
    onSuccess: async () => {
      setActionError(null);
      setCommissionTarget(null);
      await queryClient.invalidateQueries({ queryKey: ["merchants"] });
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
      title="Marchands"
      subtitle="Validation des points d’encaissement et supervision QR."
      actions={
        <div className="flex flex-wrap gap-2">
          <input
            className="field min-w-56"
            placeholder="Rechercher nom, téléphone, code"
            value={search}
            onChange={(event) => updateFilters({ q: event.target.value || null })}
          />
          <select
            className="field w-40"
            value={status}
            onChange={(event) => updateFilters({ status: event.target.value || null })}
          >
            <option value="">Tous statuts</option>
            <option value="pending">En attente</option>
            <option value="approved">Approuvé</option>
            <option value="rejected">Rejeté</option>
            <option value="suspended">Suspendu</option>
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
        <EmptyState title="Aucun marchand" message="Aucun marchand ne correspond aux filtres actuels." />
      )}
      {items.length > 0 && (
        <>
          <TableShell>
            <DataTable headers={["Marchand", "Statuts", "Code", "Solde", "Commission", "Actions"]}>
              {items.map((item) => (
                <DataRow key={item.id}>
                  <DataCell>
                    <div className="font-semibold text-white">{item.business_name || item.full_name}</div>
                    <div className="mt-1 text-slate-300">{item.full_name}</div>
                    <div className="mt-1 text-xs text-slate-500">{item.phone || "—"}</div>
                    <div className="mt-1 text-xs text-slate-500">{item.category || "Sans catégorie"}</div>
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
                  <DataCell>{item.public_code || item.qr_code || "—"}</DataCell>
                  <DataCell>{formatMoney(item.balance ?? 0)}</DataCell>
                  <DataCell>
                    <div>{item.commission_rate ?? 0.5}%</div>
                    <div className="mt-1 text-xs text-slate-500">
                      Créé {formatDateTime(item.created_at)}
                    </div>
                  </DataCell>
                  <DataCell className="min-w-64">
                    <div className="flex flex-wrap gap-2">
                      {item.status === "pending" && (
                        <>
                          <button
                            className="button-primary"
                            onClick={() => {
                              setActionError(null);
                              setStatusTarget({
                                merchant: item,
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
                                merchant: item,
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
                              merchant: item,
                              nextStatus: "suspended",
                              isActive: false,
                            });
                          }}
                        >
                          Suspendre
                        </button>
                      )}
                      {item.status === "suspended" && (
                        <button
                          className="button-primary"
                          onClick={() => {
                            setActionError(null);
                            setStatusTarget({
                              merchant: item,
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

      <MerchantStatusDialog
        target={statusTarget}
        isPending={mutation.isPending}
        onClose={() => setStatusTarget(null)}
        onConfirm={async (reason) => {
          if (!statusTarget) return;
          await mutation.mutateAsync({
            merchantId: statusTarget.merchant.id,
            status: statusTarget.nextStatus,
            isActive: statusTarget.isActive,
            reason,
          });
        }}
      />

      <MerchantCommissionDialog
        target={commissionTarget}
        isPending={commissionMutation.isPending}
        onClose={() => setCommissionTarget(null)}
        onConfirm={async (rate, reason) => {
          if (!commissionTarget) return;
          await commissionMutation.mutateAsync({
            merchantId: commissionTarget.id,
            rate,
            reason,
          });
        }}
      />
    </Panel>
  );
}

function MerchantStatusDialog(props: {
  target: {
    merchant: MerchantEntry;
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

  return (
    <Modal
      open={Boolean(props.target)}
      title="Mettre à jour le statut marchand"
      description="Cette décision impacte directement l’encaissement marchand."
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
              {props.target.merchant.business_name || props.target.merchant.full_name}
            </div>
            <div className="mt-1 text-xs text-slate-500">
              {props.target.merchant.public_code || props.target.merchant.qr_code || "Sans code"}
            </div>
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
            placeholder="Expliquez la décision sur ce point d’encaissement."
          />
        </label>
      </div>
    </Modal>
  );
}

function MerchantCommissionDialog(props: {
  target: MerchantEntry | null;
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
      title="Mettre à jour la commission marchand"
      description="Le taux s’applique aux prochains paiements marchand."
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
              {props.target.business_name || props.target.full_name}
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
            placeholder="Expliquez la mise à jour du taux."
          />
        </label>
      </div>
    </Modal>
  );
}
