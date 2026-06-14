import { useMemo, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { callRpc } from "../../lib/rpc";
import type { PagedResponse, TransactionEntry } from "../../lib/types";
import {
  formatDateTime,
  formatMoney,
  readPageParam,
  readSearchParam,
  withUpdatedSearchParams,
} from "../../lib/utils";
import {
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
import { useSearchParams } from "react-router-dom";

export function TransactionsPage() {
  const [searchParams, setSearchParams] = useSearchParams();
  const [selected, setSelected] = useState<TransactionEntry | null>(null);

  const type = readSearchParam(searchParams, "type");
  const status = readSearchParam(searchParams, "status");
  const userId = readSearchParam(searchParams, "user");
  const page = readPageParam(searchParams);

  const params = useMemo(
    () => ({
      p_page: page,
      p_limit: 30,
      ...(type ? { p_type: type } : {}),
      ...(status ? { p_status: status } : {}),
      ...(userId ? { p_user_id: userId } : {}),
    }),
    [page, status, type, userId],
  );

  const query = useQuery({
    queryKey: ["transactions", params],
    queryFn: () =>
      callRpc<PagedResponse<TransactionEntry>>("support_list_transactions", params),
  });

  const items = query.data?.data ?? [];
  const total = query.data?.total ?? 0;
  const limit = query.data?.limit ?? 30;

  function updateFilters(updates: Record<string, string | null>) {
    setSearchParams(withUpdatedSearchParams(searchParams, updates, { resetPage: true }));
  }

  return (
    <Panel
      title="Transactions"
      subtitle="Vue support sur le trafic, les statuts et les frais."
      actions={
        <div className="flex flex-wrap gap-2">
          <select
            className="field w-44"
            value={type}
            onChange={(event) => updateFilters({ type: event.target.value || null })}
          >
            <option value="">Tous types</option>
            <option value="transfer">Transfert</option>
            <option value="cashin">Dépôt</option>
            <option value="cashout">Retrait</option>
            <option value="payment">Paiement</option>
            <option value="reversal">Reversal</option>
          </select>
          <select
            className="field w-40"
            value={status}
            onChange={(event) => updateFilters({ status: event.target.value || null })}
          >
            <option value="">Tous statuts</option>
            <option value="completed">Complété</option>
            <option value="failed">Échec</option>
            <option value="cancelled">Annulé</option>
            <option value="pending">En attente</option>
          </select>
          {userId && (
            <button
              className="button-secondary"
              onClick={() => updateFilters({ user: null })}
            >
              Retirer filtre compte
            </button>
          )}
        </div>
      }
    >
      <QueryState isLoading={query.isLoading} error={query.error?.message} />
      {!query.isLoading && !query.error && items.length === 0 && (
        <EmptyState
          title="Aucune transaction"
          message="Aucun résultat avec les filtres actuels."
        />
      )}
      {items.length > 0 && (
        <>
          <TableShell>
            <DataTable
              headers={[
                "Référence",
                "Type",
                "Statut",
                "Montant",
                "Frais",
                "Expéditeur",
                "Destinataire",
                "Date",
                "Détail",
              ]}
            >
              {items.map((item) => (
                <DataRow key={item.id}>
                  <DataCell>
                    <div className="font-semibold text-white">{item.reference || "—"}</div>
                    <div className="mt-1 text-xs text-slate-500">{item.id}</div>
                  </DataCell>
                  <DataCell>{item.type}</DataCell>
                  <DataCell>
                    <Badge
                      tone={
                        item.status === "completed"
                          ? "success"
                          : item.status === "pending"
                            ? "warning"
                            : "danger"
                      }
                    >
                      {item.status}
                    </Badge>
                  </DataCell>
                  <DataCell>{formatMoney(item.amount ?? 0)}</DataCell>
                  <DataCell>{formatMoney(item.fees ?? 0)}</DataCell>
                  <DataCell>{item.sender_name || item.sender_phone || "—"}</DataCell>
                  <DataCell>{item.receiver_name || item.receiver_phone || "—"}</DataCell>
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

      <TransactionDetailModal
        item={selected}
        onClose={() => setSelected(null)}
      />
    </Panel>
  );
}

function TransactionDetailModal(props: {
  item: TransactionEntry | null;
  onClose: () => void;
}) {
  const item = props.item;
  const totalDebit = (item?.amount ?? 0) + (item?.fees ?? 0);

  return (
    <Modal
      open={Boolean(item)}
      title={item?.reference || "Détail transaction"}
      description="Vue support sur les participants, les frais et le contexte de l’opération."
      onClose={props.onClose}
      maxWidthClassName="max-w-3xl"
      footer={
        <button className="button-secondary" onClick={props.onClose}>
          Fermer
        </button>
      }
    >
      {item && (
        <div className="space-y-5">
          <DetailCard title="Synthèse">
            <DetailGrid>
              <DetailItem label="Type" value={item.type} />
              <DetailItem
                label="Statut"
                value={
                  <Badge
                    tone={
                      item.status === "completed"
                        ? "success"
                        : item.status === "pending"
                          ? "warning"
                          : "danger"
                    }
                  >
                    {item.status}
                  </Badge>
                }
              />
              <DetailItem label="Montant" value={formatMoney(item.amount ?? 0)} />
              <DetailItem label="Frais" value={formatMoney(item.fees ?? 0)} />
              <DetailItem label="Total débité" value={formatMoney(totalDebit)} />
              <DetailItem label="Date" value={formatDateTime(item.created_at)} />
              <DetailItem label="Description" value={item.description || "—"} className="sm:col-span-2" />
            </DetailGrid>
          </DetailCard>

          <div className="grid gap-5 lg:grid-cols-2">
            <DetailCard title="Expéditeur">
              <DetailGrid className="sm:grid-cols-1">
                <DetailItem label="Nom" value={item.sender_name || "—"} />
                <DetailItem label="Téléphone" value={item.sender_phone || "—"} />
              </DetailGrid>
            </DetailCard>
            <DetailCard title="Destinataire">
              <DetailGrid className="sm:grid-cols-1">
                <DetailItem label="Nom" value={item.receiver_name || "—"} />
                <DetailItem label="Téléphone" value={item.receiver_phone || "—"} />
              </DetailGrid>
            </DetailCard>
          </div>
        </div>
      )}
    </Modal>
  );
}
