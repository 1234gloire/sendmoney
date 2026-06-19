import { useMemo, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { useSearchParams } from "react-router-dom";
import { callRpc } from "../../lib/rpc";
import type { RemittanceActionItem } from "../../lib/types";
import { formatDateTime, formatMoney, readSearchParam, withUpdatedSearchParams } from "../../lib/utils";
import {
  Badge,
  DataCell,
  DataRow,
  DataTable,
  EmptyState,
  Panel,
  QueryState,
  TableShell,
} from "../../components/ui";
import {
  RemittanceDetailModal,
  remittanceRecipientName,
  remittanceStatusLabel,
  remittanceStatusTone,
} from "./remittances-page";

function actionReasonLabel(reason: string): string {
  switch (reason) {
    case "refund_pending":
      return "Remboursement à suivre";
    case "stale_collecting":
      return "Collecte bloquée";
    case "stale_disbursing":
      return "Décaissement bloqué";
    case "failed_recent":
      return "Échec récent";
    default:
      return reason;
  }
}

function actionReasonTone(reason: string) {
  return reason === "failed_recent" ? "danger" : "warning";
}

function supportCaseLabel(status?: string | null): string {
  switch (status) {
    case "open":
      return "Ouvert";
    case "investigating":
      return "En cours";
    case "resolved":
      return "Résolu";
    default:
      return "Aucun dossier";
  }
}

function supportCaseTone(status?: string | null) {
  switch (status) {
    case "open":
      return "info";
    case "investigating":
      return "warning";
    case "resolved":
      return "success";
    default:
      return "neutral";
  }
}

function ageLabel(minutes: number): string {
  if (!Number.isFinite(minutes) || minutes < 0) return "—";
  if (minutes < 60) return `${minutes} min`;
  const hours = Math.floor(minutes / 60);
  const rest = minutes % 60;
  if (hours < 24) return rest > 0 ? `${hours} h ${rest} min` : `${hours} h`;
  const days = Math.floor(hours / 24);
  const dayHours = hours % 24;
  return dayHours > 0 ? `${days} j ${dayHours} h` : `${days} j`;
}

export function RemittanceActionPage() {
  const [searchParams, setSearchParams] = useSearchParams();
  const [selected, setSelected] = useState<RemittanceActionItem | null>(null);
  const caseFilter = readSearchParam(searchParams, "case");

  const params = useMemo(
    () => ({
      ...(caseFilter ? { p_case: caseFilter } : {}),
    }),
    [caseFilter],
  );

  const query = useQuery({
    queryKey: ["remittance-action-items", params],
    queryFn: () =>
      callRpc<RemittanceActionItem[]>(
        "support_list_remittance_action_items",
        params,
      ),
  });

  const items = query.data ?? [];

  function updateCase(value: string) {
    setSearchParams(
      withUpdatedSearchParams(searchParams, {
        case: value || null,
      }),
    );
  }

  return (
    <Panel
      title="À traiter"
      subtitle="File opérationnelle des transferts internationaux qui demandent une revue support/admin."
      actions={
        <select
          className="field w-64"
          value={caseFilter}
          onChange={(event) => updateCase(event.target.value)}
        >
          <option value="">Tous les cas</option>
          <option value="refund_pending">Remboursements à suivre</option>
          <option value="stale_collecting">Collectes bloquées</option>
          <option value="stale_disbursing">Décaissements bloqués</option>
          <option value="failed_recent">Échecs récents</option>
        </select>
      }
    >
      <QueryState isLoading={query.isLoading} error={query.error?.message} />
      {!query.isLoading && !query.error && items.length === 0 && (
        <EmptyState
          title="Aucun transfert à traiter"
          message="La file opérationnelle est vide pour le filtre actuel."
        />
      )}
      {items.length > 0 && (
        <TableShell>
          <DataTable
            headers={[
              "Priorité",
              "Référence",
              "Statut",
              "Corridor",
              "Montant",
              "Expéditeur",
              "Bénéficiaire",
              "Dossier",
              "Âge",
              "Détail",
            ]}
          >
            {items.map((item) => (
              <DataRow key={item.id}>
                <DataCell>
                  <Badge tone={actionReasonTone(item.action_reason)}>
                    {actionReasonLabel(item.action_reason)}
                  </Badge>
                </DataCell>
                <DataCell>
                  <div className="font-semibold text-white">
                    {item.reference || "—"}
                  </div>
                  <div className="mt-1 text-xs text-slate-500">
                    {formatDateTime(item.created_at)}
                  </div>
                </DataCell>
                <DataCell>
                  <Badge tone={remittanceStatusTone(item.status)}>
                    {remittanceStatusLabel(item.status)}
                  </Badge>
                </DataCell>
                <DataCell>
                  {item.send_country} → {item.receive_country}
                </DataCell>
                <DataCell>
                  {formatMoney(item.total_charged ?? 0)} {item.send_currency}
                </DataCell>
                <DataCell>{item.sender_name || item.sender_phone || "—"}</DataCell>
                <DataCell>{remittanceRecipientName(item)}</DataCell>
                <DataCell>
                  <Badge tone={supportCaseTone(item.support_case_status)}>
                    {supportCaseLabel(item.support_case_status)}
                  </Badge>
                  {item.support_case_priority && (
                    <div className="mt-1 text-xs text-slate-500">
                      {item.support_case_priority}
                    </div>
                  )}
                </DataCell>
                <DataCell>{ageLabel(item.action_age_minutes)}</DataCell>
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
      )}

      <RemittanceDetailModal item={selected} onClose={() => setSelected(null)} />
    </Panel>
  );
}
