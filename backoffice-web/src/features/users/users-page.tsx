import { useMemo } from "react";
import { useQuery } from "@tanstack/react-query";
import { Link, useSearchParams } from "react-router-dom";
import { callRpc } from "../../lib/rpc";
import type { PagedResponse, UserEntry } from "../../lib/types";
import { formatDateTime, formatMoney, readPageParam, readSearchParam, withUpdatedSearchParams } from "../../lib/utils";
import { Badge, DataCell, DataRow, DataTable, EmptyState, PaginationControls, Panel, QueryState, TableShell } from "../../components/ui";

export function UsersPage() {
  const [searchParams, setSearchParams] = useSearchParams();
  const search = readSearchParam(searchParams, "q");
  const role = readSearchParam(searchParams, "role");
  const status = readSearchParam(searchParams, "status");
  const page = readPageParam(searchParams);

  const params = useMemo(
    () => ({
      p_query: search,
      p_page: page,
      p_limit: 30,
      ...(role ? { p_role: role } : {}),
      ...(status ? { p_status: status } : {}),
    }),
    [page, role, search, status],
  );

  const query = useQuery({
    queryKey: ["users", params],
    queryFn: () => callRpc<PagedResponse<UserEntry>>("support_search_users", params),
  });

  const items = query.data?.data ?? [];
  const total = query.data?.total ?? 0;
  const limit = query.data?.limit ?? 30;

  function updateFilters(updates: Record<string, string | null>) {
    setSearchParams(withUpdatedSearchParams(searchParams, updates, { resetPage: true }));
  }

  return (
    <Panel
      title="Utilisateurs"
      subtitle="Recherche support sur les comptes, statuts, rôles et soldes."
      actions={
        <div className="flex flex-wrap gap-2">
          <input
            className="field min-w-56"
            placeholder="Rechercher nom ou téléphone"
            value={search}
            onChange={(event) => updateFilters({ q: event.target.value || null })}
          />
          <select
            className="field w-40"
            value={role}
            onChange={(event) => updateFilters({ role: event.target.value || null })}
          >
            <option value="">Tous rôles</option>
            <option value="user">Client</option>
            <option value="agent">Agent</option>
            <option value="merchant">Marchand</option>
            <option value="support">Support</option>
            <option value="admin">Admin</option>
          </select>
          <select
            className="field w-40"
            value={status}
            onChange={(event) => updateFilters({ status: event.target.value || null })}
          >
            <option value="">Tous statuts</option>
            <option value="active">Actif</option>
            <option value="suspended">Suspendu</option>
            <option value="pending">En attente</option>
          </select>
        </div>
      }
    >
      <QueryState isLoading={query.isLoading} error={query.error?.message} />
      {!query.isLoading && !query.error && items.length === 0 && (
        <EmptyState title="Aucun utilisateur" message="Aucun résultat avec les filtres actuels." />
      )}
      {items.length > 0 && (
        <>
          <TableShell>
            <DataTable headers={["Nom", "Téléphone", "Rôle", "KYC", "Statut", "Solde", "Créé", "Détail"]}>
              {items.map((item) => (
                <DataRow key={item.id}>
                  <DataCell>
                    <div className="font-semibold text-white">{item.full_name || "Sans nom"}</div>
                    <div className="mt-1 text-xs text-slate-500">{item.id}</div>
                  </DataCell>
                  <DataCell>{item.phone || "—"}</DataCell>
                  <DataCell>{item.role}</DataCell>
                  <DataCell>{item.kyc_tier}</DataCell>
                  <DataCell>
                    <Badge tone={item.status === "active" ? "success" : item.status === "pending" ? "warning" : "danger"}>
                      {item.status}
                    </Badge>
                  </DataCell>
                  <DataCell>{formatMoney(item.balance ?? 0)}</DataCell>
                  <DataCell>{formatDateTime(item.created_at)}</DataCell>
                  <DataCell className="w-32">
                    <Link to={`/users/${item.id}`} className="button-secondary w-full">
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
