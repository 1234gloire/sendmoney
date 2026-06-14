import { X } from "lucide-react";
import { NavLink } from "react-router-dom";
import type { ReactNode } from "react";
import { cn } from "../lib/utils";

export function Panel(props: {
  title?: string;
  subtitle?: string;
  actions?: ReactNode;
  children: ReactNode;
  className?: string;
}) {
  return (
    <section className={cn("panel p-5", props.className)}>
      {(props.title || props.subtitle || props.actions) && (
        <div className="mb-5 flex flex-wrap items-start justify-between gap-3">
          <div>
            {props.title && (
              <h2 className="text-lg font-semibold text-white">{props.title}</h2>
            )}
            {props.subtitle && (
              <p className="mt-1 text-sm text-slate-400">{props.subtitle}</p>
            )}
          </div>
          {props.actions}
        </div>
      )}
      {props.children}
    </section>
  );
}

export function StatCard(props: {
  label: string;
  value: string;
  hint?: string;
}) {
  return (
    <div className="panel-soft p-4">
      <p className="text-sm text-slate-400">{props.label}</p>
      <p className="mt-3 text-2xl font-bold text-white">{props.value}</p>
      {props.hint && <p className="mt-2 text-xs text-slate-500">{props.hint}</p>}
    </div>
  );
}

export function Badge(props: {
  tone?: "neutral" | "success" | "warning" | "danger" | "info";
  children: ReactNode;
}) {
  const toneClass = {
    neutral: "border-stroke text-slate-300 bg-panelSoft",
    success: "border-emerald-500/40 bg-emerald-500/10 text-emerald-300",
    warning: "border-amber-500/40 bg-amber-500/10 text-amber-300",
    danger: "border-rose-500/40 bg-rose-500/10 text-rose-300",
    info: "border-cyan-500/40 bg-cyan-500/10 text-cyan-300",
  }[props.tone ?? "neutral"];

  return <span className={cn("badge", toneClass)}>{props.children}</span>;
}

export function TableShell(props: { children: ReactNode }) {
  return <div className="overflow-x-auto">{props.children}</div>;
}

export function DataTable(props: {
  headers: string[];
  children: ReactNode;
}) {
  return (
    <table className="min-w-full border-separate border-spacing-y-2">
      <thead>
        <tr>
          {props.headers.map((header) => (
            <th
              key={header}
              className="px-3 py-2 text-left text-xs font-semibold uppercase tracking-wide text-slate-500"
            >
              {header}
            </th>
          ))}
        </tr>
      </thead>
      <tbody>{props.children}</tbody>
    </table>
  );
}

export function DataRow(props: { children: ReactNode }) {
  return (
    <tr className="rounded-2xl bg-panelSoft text-sm text-slate-200">
      {props.children}
    </tr>
  );
}

export function DataCell(props: {
  children: ReactNode;
  className?: string;
  colSpan?: number;
}) {
  return (
    <td className={cn("px-3 py-3 align-top", props.className)} colSpan={props.colSpan}>
      {props.children}
    </td>
  );
}

export function EmptyState(props: { title: string; message: string }) {
  return (
    <div className="panel-soft flex min-h-52 flex-col items-center justify-center p-8 text-center">
      <p className="text-lg font-semibold text-white">{props.title}</p>
      <p className="mt-2 max-w-md text-sm text-slate-400">{props.message}</p>
    </div>
  );
}

export function Modal(props: {
  open: boolean;
  title: string;
  description?: string;
  children: ReactNode;
  footer?: ReactNode;
  onClose: () => void;
  maxWidthClassName?: string;
}) {
  if (!props.open) return null;

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center p-4">
      <button
        className="absolute inset-0 bg-ink/80 backdrop-blur-sm"
        onClick={props.onClose}
        aria-label="Fermer"
      />
      <div
        className={cn(
          "panel relative z-10 max-h-[90vh] w-full overflow-y-auto p-5",
          props.maxWidthClassName ?? "max-w-2xl",
        )}
      >
        <div className="flex items-start justify-between gap-4">
          <div>
            <h3 className="text-lg font-semibold text-white">{props.title}</h3>
            {props.description && (
              <p className="mt-1 text-sm text-slate-400">{props.description}</p>
            )}
          </div>
          <button
            className="rounded-2xl border border-stroke bg-panelSoft p-2 text-slate-400 transition hover:text-white"
            onClick={props.onClose}
            aria-label="Fermer"
          >
            <X className="size-4" />
          </button>
        </div>
        <div className="mt-5">{props.children}</div>
        {props.footer && (
          <div className="mt-5 flex flex-wrap justify-end gap-3">{props.footer}</div>
        )}
      </div>
    </div>
  );
}

export function DetailCard(props: {
  title: string;
  subtitle?: string;
  children: ReactNode;
  actions?: ReactNode;
}) {
  return (
    <div className="panel-soft p-5">
      <div className="mb-4 flex flex-wrap items-start justify-between gap-3">
        <div>
          <h3 className="text-base font-semibold text-white">{props.title}</h3>
          {props.subtitle && (
            <p className="mt-1 text-sm text-slate-400">{props.subtitle}</p>
          )}
        </div>
        {props.actions}
      </div>
      {props.children}
    </div>
  );
}

export function DetailGrid(props: { children: ReactNode; className?: string }) {
  return (
    <dl className={cn("grid gap-4 sm:grid-cols-2", props.className)}>{props.children}</dl>
  );
}

export function DetailItem(props: {
  label: string;
  value: ReactNode;
  className?: string;
}) {
  return (
    <div className={cn("rounded-2xl border border-stroke bg-shell/70 p-4", props.className)}>
      <dt className="text-xs uppercase tracking-wide text-slate-500">{props.label}</dt>
      <dd className="mt-2 text-sm font-medium text-white">{props.value}</dd>
    </div>
  );
}

export function ActionError(props: { message?: string | null }) {
  if (!props.message) return null;

  return (
    <div className="rounded-2xl border border-rose-500/30 bg-rose-500/10 p-4 text-sm text-rose-300">
      {props.message}
    </div>
  );
}

export function PaginationControls(props: {
  page: number;
  total: number;
  limit: number;
  onPageChange: (page: number) => void;
}) {
  const totalPages = Math.max(1, Math.ceil(props.total / props.limit));
  const from = props.total === 0 ? 0 : (props.page - 1) * props.limit + 1;
  const to = Math.min(props.page * props.limit, props.total);

  return (
    <div className="mt-5 flex flex-wrap items-center justify-between gap-3">
      <p className="text-sm text-slate-400">
        {props.total === 0
          ? "Aucun résultat"
          : `${from}–${to} sur ${props.total} résultat${props.total > 1 ? "s" : ""}`}
      </p>
      <div className="flex items-center gap-2">
        <button
          className="button-secondary"
          onClick={() => props.onPageChange(props.page - 1)}
          disabled={props.page <= 1}
        >
          Précédent
        </button>
        <span className="text-sm text-slate-400">
          Page {props.page} / {totalPages}
        </span>
        <button
          className="button-secondary"
          onClick={() => props.onPageChange(props.page + 1)}
          disabled={props.page >= totalPages}
        >
          Suivant
        </button>
      </div>
    </div>
  );
}

export function QueryState(props: {
  isLoading: boolean;
  error?: string | null;
  loadingLabel?: string;
}) {
  if (props.isLoading) {
    return (
      <div className="panel-soft p-6 text-sm text-slate-400">
        {props.loadingLabel ?? "Chargement..."}
      </div>
    );
  }

  if (props.error) {
    return (
      <div className="panel-soft border border-rose-500/30 bg-rose-500/5 p-6 text-sm text-rose-300">
        {props.error}
      </div>
    );
  }

  return null;
}

export function FilterLink(props: { to: string; label: string; end?: boolean }) {
  return (
    <NavLink
      to={props.to}
      end={props.end}
      className={({ isActive }) =>
        cn(
          "rounded-2xl px-3 py-2 text-sm font-medium transition",
          isActive
            ? "bg-accentSoft text-accent"
            : "text-slate-400 hover:bg-panelSoft hover:text-white",
        )
      }
    >
      {props.label}
    </NavLink>
  );
}
