import { useMemo } from "react";
import { useQuery } from "@tanstack/react-query";
import { useSearchParams } from "react-router-dom";
import { callRpc } from "../../lib/rpc";
import type { AuditEntry, PagedResponse } from "../../lib/types";
import { formatDateTime, readPageParam, readSearchParam, withUpdatedSearchParams } from "../../lib/utils";
import { DataCell, DataRow, DataTable, EmptyState, PaginationControls, Panel, QueryState, TableShell } from "../../components/ui";

export function AuditPage() {
  const [searchParams, setSearchParams] = useSearchParams();
  const entityType = readSearchParam(searchParams, "entity");
  const action = readSearchParam(searchParams, "action");
  const page = readPageParam(searchParams);

  const params = useMemo(
    () => ({
      p_page: page,
      p_limit: 50,
      ...(entityType ? { p_entity_type: entityType } : {}),
      ...(action ? { p_action: action } : {}),
    }),
    [action, entityType, page],
  );

  const query = useQuery({
    queryKey: ["audit", params],
    queryFn: () => callRpc<PagedResponse<AuditEntry>>("admin_get_audit_logs", params),
  });

  const items = query.data?.data ?? [];
  const total = query.data?.total ?? 0;
  const limit = query.data?.limit ?? 50;

  function updateFilters(updates: Record<string, string | null>) {
    setSearchParams(withUpdatedSearchParams(searchParams, updates, { resetPage: true }));
  }

  return (
    <Panel
      title="Audit Logs"
      subtitle="Traçabilité des actions support et admin."
      actions={
        <div className="flex gap-2">
          <input
            className="field w-44"
            placeholder="entity_type"
            value={entityType}
            onChange={(event) => updateFilters({ entity: event.target.value || null })}
          />
          <input
            className="field w-44"
            placeholder="action"
            value={action}
            onChange={(event) => updateFilters({ action: event.target.value || null })}
          />
        </div>
      }
    >
      <QueryState isLoading={query.isLoading} error={query.error?.message} />
      {!query.isLoading && !query.error && items.length === 0 && (
        <EmptyState title="Aucun log" message="Aucun événement d’audit avec ces filtres." />
      )}
      {items.length > 0 && (
        <>
          <TableShell>
            <DataTable headers={["Action", "Entité", "Acteur", "Cible", "Date", "Metadata"]}>
              {items.map((item) => (
                <DataRow key={item.id}>
                  <DataCell>{item.action}</DataCell>
                  <DataCell>
                    <div>{item.entity_type}</div>
                    <div className="mt-1 text-xs text-slate-500">{item.entity_id || "—"}</div>
                  </DataCell>
                  <DataCell>
                    <div>{item.actor_name || "—"}</div>
                    <div className="mt-1 text-xs text-slate-500">{item.actor_role || "—"}</div>
                  </DataCell>
                  <DataCell>{item.target_name || "—"}</DataCell>
                  <DataCell>{formatDateTime(item.created_at)}</DataCell>
                  <DataCell className="max-w-sm">
                    <pre className="overflow-hidden text-ellipsis whitespace-pre-wrap text-xs text-slate-400">
                      {JSON.stringify(item.metadata ?? {}, null, 2)}
                    </pre>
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
    </Panel>
  );
}
