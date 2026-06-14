import { useQuery } from "@tanstack/react-query";
import { callRpc } from "../../lib/rpc";
import { formatMoney } from "../../lib/utils";
import type { DashboardStats } from "../../lib/types";
import { Panel, QueryState, StatCard } from "../../components/ui";

export function DashboardPage() {
  const query = useQuery({
    queryKey: ["dashboard"],
    queryFn: () => callRpc<DashboardStats>("admin_get_dashboard_stats"),
  });

  const stats = query.data;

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
    </div>
  );
}
