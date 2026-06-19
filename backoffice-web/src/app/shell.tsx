import { Bell, LayoutDashboard, ReceiptText, ShieldAlert, Store, Users, Wallet, BadgeCheck, ScrollText, LogOut, Send, ListChecks } from "lucide-react";
import { Link, NavLink, useLocation } from "react-router-dom";
import type { ReactNode } from "react";
import { useAuth } from "../features/auth/auth-context";
import { cn } from "../lib/utils";

type NavItem = {
  to: string;
  label: string;
  icon: ReactNode;
  roles: Array<"admin" | "support">;
};

const navItems: NavItem[] = [
  { to: "/dashboard", label: "Dashboard", icon: <LayoutDashboard className="size-4" />, roles: ["admin"] },
  { to: "/users", label: "Utilisateurs", icon: <Users className="size-4" />, roles: ["admin", "support"] },
  { to: "/transactions", label: "Transactions", icon: <ReceiptText className="size-4" />, roles: ["admin", "support"] },
  { to: "/remittances", label: "Transferts internationaux", icon: <Send className="size-4" />, roles: ["admin", "support"] },
  { to: "/remittances/action-required", label: "À traiter", icon: <ListChecks className="size-4" />, roles: ["admin", "support"] },
  { to: "/agents", label: "Agents", icon: <Wallet className="size-4" />, roles: ["admin"] },
  { to: "/merchants", label: "Marchands", icon: <Store className="size-4" />, roles: ["admin"] },
  { to: "/kyc", label: "KYC / Documents", icon: <BadgeCheck className="size-4" />, roles: ["admin"] },
  { to: "/disputes", label: "Incidents", icon: <ShieldAlert className="size-4" />, roles: ["admin", "support"] },
  { to: "/audit", label: "Audit Logs", icon: <ScrollText className="size-4" />, roles: ["admin"] },
];

export function AppShell({ children }: { children: ReactNode }) {
  const location = useLocation();
  const { profile, role, signOut } = useAuth();

  const pageTitle =
    [...navItems]
      .sort((a, b) => b.to.length - a.to.length)
      .find((item) => location.pathname.startsWith(item.to))?.label ?? "Backoffice";

  return (
    <div className="min-h-screen bg-ink text-white">
      <div className="grid min-h-screen lg:grid-cols-[280px_1fr]">
        <aside className="border-r border-stroke bg-shell px-5 py-6">
          <Link to="/dashboard" className="block">
            <div className="rounded-3xl border border-stroke bg-panel p-5">
              <p className="text-xs uppercase tracking-[0.28em] text-accent">SendMoney</p>
              <p className="mt-3 text-2xl font-bold">Backoffice</p>
              <p className="mt-2 text-sm text-slate-400">
                Supervision opérationnelle admin et support.
              </p>
            </div>
          </Link>

          <nav className="mt-8 space-y-2">
            {navItems
              .filter((item) => role && item.roles.includes(role))
              .map((item) => (
                <NavLink
                  key={item.to}
                  to={item.to}
                  className={({ isActive }) =>
                    cn(
                      "flex items-center gap-3 rounded-2xl px-4 py-3 text-sm font-medium transition",
                      isActive
                        ? "bg-accentSoft text-accent"
                        : "text-slate-400 hover:bg-panel hover:text-white",
                    )
                  }
                >
                  {item.icon}
                  {item.label}
                </NavLink>
              ))}
          </nav>

          <div className="mt-8 rounded-3xl border border-stroke bg-panel p-4">
            <p className="text-xs uppercase tracking-[0.24em] text-slate-500">Session</p>
            <p className="mt-3 font-semibold">{profile?.full_name ?? "Utilisateur"}</p>
            <p className="mt-1 text-sm text-slate-400">{role ?? "Aucun rôle"}</p>
            <button
              className="button-secondary mt-4 w-full gap-2"
              onClick={() => void signOut()}
            >
              <LogOut className="size-4" />
              Déconnexion
            </button>
          </div>
        </aside>

        <main className="min-w-0">
          <header className="sticky top-0 z-20 border-b border-stroke bg-ink/95 px-6 py-5 backdrop-blur">
            <div className="flex items-center justify-between gap-4">
              <div>
                <p className="text-xs uppercase tracking-[0.24em] text-slate-500">
                  Poste de contrôle
                </p>
                <h1 className="mt-2 text-2xl font-semibold">{pageTitle}</h1>
              </div>
              <button className="button-secondary gap-2">
                <Bell className="size-4" />
                Journal actif
              </button>
            </div>
          </header>

          <div className="px-6 py-6">{children}</div>
        </main>
      </div>
    </div>
  );
}
