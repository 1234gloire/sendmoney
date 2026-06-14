import { useMemo } from "react";
import { useQuery } from "@tanstack/react-query";
import { Link, useSearchParams } from "react-router-dom";
import { callRpc } from "../../lib/rpc";
import type { DisputeListResponse } from "../../lib/types";
import { formatDateTime, formatMoney, readPageParam, readSearchParam, withUpdatedSearchParams } from "../../lib/utils";
import { Badge, DataCell, DataRow, DataTable, EmptyState, PaginationControls, Panel, QueryState, TableShell } from "../../components/ui";

export function DisputesPage() {
  const [searchParams, setSearchParams] = useSearchParams();
  const status = readSearchParam(searchParams, "status");
  const type = readSearchParam(searchParams, "type");
  const page = readPageParam(searchParams);

  const params = useMemo(
    () => ({
      p_page: page,
      p_limit: 30,
      ...(status ? { p_status: status } : {}),
      ...(type ? { p_type: type } : {}),
    }),
    [page, status, type],
  );

  const query = useQuery({
    queryKey: ["disputes", params],
    queryFn: () => callRpc<DisputeListResponse>("admin_list_disputes", params),
  });

  const items = query.data?.items ?? [];
  const total = query.data?.total ?? 0;

  function updateFilters(updates: Record<string, string | null>) {
    setSearchParams(withUpdatedSearchParams(searchParams, updates, { resetPage: true }));
  }

  return (
    <Panel
      title="Incidents"
      subtitle="Traitement des litiges, erreurs opérationnelles et besoin de reversal."
      actions={
        <div className="flex gap-2">
          <select
            className="field w-44"
            value={status}
            onChange={(event) => updateFilters({ status: event.target.value || null })}
          >
            <option value="">Tous statuts</option>
            <option value="open">Ouvert</option>
            <option value="investigating">En cours</option>
            <option value="resolved">Résolu</option>
            <option value="rejected">Rejeté</option>
            <option value="reversed">Reversé</option>
          </select>
          <select
            className="field w-52"
            value={type}
            onChange={(event) => updateFilters({ type: event.target.value || null })}
          >
            <option value="">Tous types</option>
            <option value="wrong_recipient">Mauvais destinataire</option>
            <option value="cash_not_received">Cash non reçu</option>
            <option value="merchant_dispute">Litige marchand</option>
            <option value="double_attempt">Double tentative</option>
            <option value="other">Autre</option>
          </select>
        </div>
      }
    >
      <QueryState isLoading={query.isLoading} error={query.error?.message} />
      {!query.isLoading && !query.error && items.length === 0 && (
        <EmptyState title="Aucun incident" message="Aucun dossier d’incident avec les filtres actuels." />
      )}
      {items.length > 0 && (
        <>
          <TableShell>
            <DataTable headers={["Référence", "Type", "Statut", "Montant", "Reporter", "Créé", "Détail"]}>
              {items.map((item) => (
                <DataRow key={item.id}>
                  <DataCell>
                    <div className="font-semibold text-white">{item.tx_reference || "—"}</div>
                    <div className="mt-1 text-xs text-slate-500">{item.id}</div>
                  </DataCell>
                  <DataCell>{item.type}</DataCell>
                  <DataCell>
                    <Badge tone={item.status === "resolved" || item.status === "reversed" ? "success" : item.status === "investigating" ? "warning" : "info"}>
                      {item.status}
                    </Badge>
                  </DataCell>
                  <DataCell>
                    {formatMoney(item.tx_amount ?? 0)}
                    <div className="mt-1 text-xs text-slate-500">
                      Frais {formatMoney(item.tx_fees ?? 0)}
                    </div>
                  </DataCell>
                  <DataCell>
                    <div>{item.reporter_name || "—"}</div>
                    <div className="mt-1 text-xs text-slate-500">{item.reporter_phone || "—"}</div>
                  </DataCell>
                  <DataCell>{formatDateTime(item.created_at)}</DataCell>
                  <DataCell className="w-32">
                    <Link to={`/disputes/${item.id}`} className="button-secondary w-full">
                      Ouvrir
                    </Link>
                  </DataCell>
                </DataRow>
              ))}
            </DataTable>
          </TableShell>
          <PaginationControls
            page={page}
            total={total}
            limit={30}
            onPageChange={(nextPage) =>
              setSearchParams(withUpdatedSearchParams(searchParams, { page: nextPage }))
            }
          />
        </>
      )}
    </Panel>
  );
}
