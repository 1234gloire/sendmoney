import { Suspense, lazy, type ComponentType, type ReactNode } from "react";
import { Navigate, Outlet, Route, Routes, useLocation } from "react-router-dom";
import { useAuth } from "../features/auth/auth-context";
import { LoginPage } from "../features/auth/login-page";
import { AppShell } from "./shell";
import type { BackofficeRole } from "../lib/types";

const DashboardPage = lazyPage(() =>
  import("../features/dashboard/dashboard-page").then((module) => ({
    default: module.DashboardPage,
  })),
);
const UsersPage = lazyPage(() =>
  import("../features/users/users-page").then((module) => ({
    default: module.UsersPage,
  })),
);
const UserDetailPage = lazyPage(() =>
  import("../features/users/user-detail-page").then((module) => ({
    default: module.UserDetailPage,
  })),
);
const TransactionsPage = lazyPage(() =>
  import("../features/transactions/transactions-page").then((module) => ({
    default: module.TransactionsPage,
  })),
);
const RemittancesPage = lazyPage(() =>
  import("../features/remittances/remittances-page").then((module) => ({
    default: module.RemittancesPage,
  })),
);
const RemittanceActionPage = lazyPage(() =>
  import("../features/remittances/remittance-action-page").then((module) => ({
    default: module.RemittanceActionPage,
  })),
);
const AgentsPage = lazyPage(() =>
  import("../features/agents/agents-page").then((module) => ({
    default: module.AgentsPage,
  })),
);
const MerchantsPage = lazyPage(() =>
  import("../features/merchants/merchants-page").then((module) => ({
    default: module.MerchantsPage,
  })),
);
const KycPage = lazyPage(() =>
  import("../features/kyc/kyc-page").then((module) => ({
    default: module.KycPage,
  })),
);
const AuditPage = lazyPage(() =>
  import("../features/audit/audit-page").then((module) => ({
    default: module.AuditPage,
  })),
);
const DisputesPage = lazyPage(() =>
  import("../features/disputes/disputes-page").then((module) => ({
    default: module.DisputesPage,
  })),
);
const DisputeDetailPage = lazyPage(() =>
  import("../features/disputes/dispute-detail-page").then((module) => ({
    default: module.DisputeDetailPage,
  })),
);

export function App() {
  return (
    <Routes>
      <Route path="/login" element={<LoginPage />} />
      <Route
        path="/"
        element={
          <ProtectedRoute allowedRoles={["admin", "support"]}>
            <AppShell>
              <Suspense fallback={<RoutePageFallback />}>
                <Outlet />
              </Suspense>
            </AppShell>
          </ProtectedRoute>
        }
      >
        <Route index element={<RoleHomeRedirect />} />
        <Route
          path="dashboard"
          element={
            <ProtectedRoute allowedRoles={["admin"]}>
              <DashboardPage />
            </ProtectedRoute>
          }
        />
        <Route path="users" element={<UsersPage />} />
        <Route path="users/:userId" element={<UserDetailPage />} />
        <Route path="transactions" element={<TransactionsPage />} />
        <Route path="remittances" element={<RemittancesPage />} />
        <Route path="remittances/action-required" element={<RemittanceActionPage />} />
        <Route
          path="agents"
          element={
            <ProtectedRoute allowedRoles={["admin"]}>
              <AgentsPage />
            </ProtectedRoute>
          }
        />
        <Route
          path="merchants"
          element={
            <ProtectedRoute allowedRoles={["admin"]}>
              <MerchantsPage />
            </ProtectedRoute>
          }
        />
        <Route
          path="kyc"
          element={
            <ProtectedRoute allowedRoles={["admin"]}>
              <KycPage />
            </ProtectedRoute>
          }
        />
        <Route
          path="audit"
          element={
            <ProtectedRoute allowedRoles={["admin"]}>
              <AuditPage />
            </ProtectedRoute>
          }
        />
        <Route path="disputes" element={<DisputesPage />} />
        <Route path="disputes/:disputeId" element={<DisputeDetailPage />} />
      </Route>
      <Route path="*" element={<Navigate to="/" replace />} />
    </Routes>
  );
}

function ProtectedRoute(props: {
  allowedRoles: BackofficeRole[];
  children: ReactNode;
}) {
  const location = useLocation();
  const { loading, session, role } = useAuth();

  if (loading) {
    return (
      <div className="flex min-h-screen items-center justify-center text-slate-400">
        Chargement...
      </div>
    );
  }

  if (!session) {
    return <Navigate to="/login" replace state={{ from: location.pathname }} />;
  }

  if (!role || !props.allowedRoles.includes(role)) {
    return (
      <div className="flex min-h-screen items-center justify-center px-6 text-center">
        <div className="panel max-w-lg p-8">
          <h1 className="text-2xl font-semibold text-white">Accès refusé</h1>
          <p className="mt-3 text-sm text-slate-400">
            Ce compte n’a pas la permission d’ouvrir cette section.
          </p>
        </div>
      </div>
    );
  }

  return <>{props.children}</>;
}

function RoleHomeRedirect() {
  const { role } = useAuth();

  if (role === "support") {
    return <Navigate to="/users" replace />;
  }

  return <Navigate to="/dashboard" replace />;
}

function RoutePageFallback() {
  return (
    <div className="flex min-h-[320px] items-center justify-center rounded-3xl border border-stroke bg-shell text-sm text-slate-400">
      Chargement de la section…
    </div>
  );
}

function lazyPage<T extends ComponentType<any>>(
  loader: () => Promise<{ default: T }>,
) {
  return lazy(loader);
}
