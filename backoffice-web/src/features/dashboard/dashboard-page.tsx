import { useQuery } from "@tanstack/react-query";
import { Link } from "react-router-dom";
import { callRpc } from "../../lib/rpc";
import { formatMoney } from "../../lib/utils";
import type { DashboardStats, RemittanceDashboardStats } from "../../lib/types";
import { Badge, Panel, QueryState, StatCard } from "../../components/ui";

export function DashboardPage() {
  const query = useQuery({
    queryKey: ["dashboard"],
    queryFn: () => callRpc<DashboardStats>("admin_get_dashboard_stats"),
  });
  const remittanceQuery = useQuery({
    queryKey: ["remittance-dashboard"],
    queryFn: () =>
      callRpc<RemittanceDashboardStats>("admin_get_remittance_dashboard_stats"),
  });

  const stats = query.data;
  const remittance = remittanceQuery.data;
  const alerts = remittance?.alerts;

  return (
    <div className="space-y-6">
      <Panel
        title="Pilotage du jour"
        subtitle="Vision synthétique du trafic, des rôles terrain et de l’activité opérationnelle."
      >
        <QueryState isLoading={query.isLoading} error={query.error?.message} />
        {stats && (
          <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-4">
            <StatCard label="Utilisateurs" value={String(stats.users?.total ?? 0)} hint={`${stats.users?.active ?? 0} actifs`} />
            <StatCard label="Agents" value={String(stats.agents?.total ?? 0)} hint={`${stats.agents?.pending ?? 0} en attente`} />
            <StatCard label="Marchands" value={String(stats.merchants?.total ?? 0)} hint={`${stats.merchants?.pending ?? 0} en attente`} />
            <StatCard label="Transactions du jour" value={String(stats.transactions?.today_count ?? 0)} hint={`${stats.transactions?.today_failed ?? 0} échecs`} />
            <StatCard label="Volume du jour" value={formatMoney(stats.transactions?.today_volume ?? 0)} />
            <StatCard label="Frais du jour" value={formatMoney(stats.transactions?.today_fees ?? 0)} />
            <StatCard label="Volume total" value={formatMoney(stats.transactions?.total_volume ?? 0)} />
            <StatCard label="Frais totaux" value={formatMoney(stats.transactions?.total_fees ?? 0)} />
          </div>
        )}
      </Panel>

      <Panel
        title="Pilotage remittance"
        subtitle="Volumes, frais et alertes opérationnelles des transferts internationaux."
        actions={
          <Link className="button-secondary" to="/remittances">
            Voir les transferts
          </Link>
        }
      >
        <QueryState
          isLoading={remittanceQuery.isLoading}
          error={remittanceQuery.error?.message}
        />
        {remittance && (
          <div className="space-y-5">
            <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-4">
              <StatCard
                label="Transferts aujourd’hui"
                value={String(remittance.today?.count ?? 0)}
                hint={`${formatMoney(remittance.today?.collected ?? 0)} collectés`}
              />
              <StatCard
                label="Frais aujourd’hui"
                value={formatMoney(remittance.today?.fees ?? 0)}
              />
              <StatCard
                label="Volume 7 jours"
                value={formatMoney(remittance.last_7d?.collected ?? 0)}
                hint={`${remittance.last_7d?.count ?? 0} transfert(s)`}
              />
              <StatCard
                label="Volume 30 jours"
                value={formatMoney(remittance.last_30d?.collected ?? 0)}
                hint={`${remittance.last_30d?.count ?? 0} transfert(s)`}
              />
              <StatCard
                label="Complétés"
                value={String(remittance.status?.completed ?? 0)}
                hint={`${remittance.status?.in_progress ?? 0} en cours`}
              />
              <StatCard
                label="Échecs"
                value={String(remittance.status?.failed ?? 0)}
                hint={`${remittance.status?.refund_pending ?? 0} remboursement(s) en cours`}
              />
              <StatCard
                label="Frais 7 jours"
                value={formatMoney(remittance.last_7d?.fees ?? 0)}
              />
              <StatCard
                label="Frais 30 jours"
                value={formatMoney(remittance.last_30d?.fees ?? 0)}
              />
            </div>

            <div className="grid gap-4 xl:grid-cols-2">
              <div className="panel-soft p-4">
                <div className="mb-3 flex items-center justify-between gap-3">
                  <h3 className="font-semibold text-white">Alertes opérationnelles</h3>
                  <Badge
                    tone={
                      (alerts?.stale_collecting ?? 0) +
                        (alerts?.stale_disbursing ?? 0) +
                        (alerts?.refund_pending ?? 0) >
                      0
                        ? "warning"
                        : "success"
                    }
                  >
                    {(alerts?.stale_collecting ?? 0) +
                      (alerts?.stale_disbursing ?? 0) +
                      (alerts?.refund_pending ?? 0)}{" "}
                    alerte(s)
                  </Badge>
                </div>
                <div className="space-y-2 text-sm">
                  <AlertLink
                    label="Collectes bloquées (+30 min)"
                    count={alerts?.stale_collecting ?? 0}
                    to="/remittances/action-required?case=stale_collecting"
                  />
                  <AlertLink
                    label="Décaissements bloqués (+30 min)"
                    count={alerts?.stale_disbursing ?? 0}
                    to="/remittances/action-required?case=stale_disbursing"
                  />
                  <AlertLink
                    label="Remboursements à suivre"
                    count={alerts?.refund_pending ?? 0}
                    to="/remittances/action-required?case=refund_pending"
                  />
                </div>
              </div>

              <div className="panel-soft p-4">
                <h3 className="mb-3 font-semibold text-white">Corridors</h3>
                <div className="space-y-3">
                  {(remittance.corridors ?? []).length === 0 && (
                    <p className="text-sm text-slate-400">Aucun corridor actif.</p>
                  )}
                  {(remittance.corridors ?? []).map((corridor) => (
                    <div
                      key={`${corridor.send_country}-${corridor.receive_country}-${corridor.send_currency}`}
                      className="rounded-2xl border border-stroke bg-shell/70 p-3"
                    >
                      <div className="flex items-start justify-between gap-3">
                        <div>
                          <p className="font-semibold text-white">
                            {corridor.send_country} → {corridor.receive_country}
                          </p>
                          <p className="mt-1 text-xs text-slate-500">
                            {corridor.count} transfert(s)
                          </p>
                        </div>
                        <div className="text-right">
                          <p className="font-semibold text-white">
                            {formatMoney(corridor.collected ?? 0)}
                          </p>
                          <p className="mt-1 text-xs text-slate-500">
                            {formatMoney(corridor.fees ?? 0)} frais
                          </p>
                        </div>
                      </div>
                    </div>
                  ))}
                </div>
              </div>
            </div>
          </div>
        )}
      </Panel>
    </div>
  );
}

function AlertLink(props: { label: string; count: number; to: string }) {
  return (
    <Link
      to={props.to}
      className="flex items-center justify-between rounded-2xl border border-stroke bg-shell/70 px-4 py-3 transition hover:border-accent/50"
    >
      <span className="text-slate-300">{props.label}</span>
      <Badge tone={props.count > 0 ? "warning" : "neutral"}>{props.count}</Badge>
    </Link>
  );
}
