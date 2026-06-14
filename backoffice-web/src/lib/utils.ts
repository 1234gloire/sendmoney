export function cn(...classes: Array<string | false | null | undefined>) {
  return classes.filter(Boolean).join(" ");
}

export function formatMoney(value: number) {
  return new Intl.NumberFormat("fr-FR", {
    maximumFractionDigits: 0,
  }).format(value) + " FCFA";
}

export function formatDateTime(value: string | Date) {
  const date = typeof value === "string" ? new Date(value) : value;
  return new Intl.DateTimeFormat("fr-FR", {
    dateStyle: "medium",
    timeStyle: "short",
  }).format(date);
}

export function parseError(error: unknown) {
  if (error instanceof Error) return error.message;
  return "Une erreur est survenue.";
}

export function readSearchParam(
  searchParams: URLSearchParams,
  key: string,
  fallback = "",
) {
  return searchParams.get(key) ?? fallback;
}

export function readPageParam(
  searchParams: URLSearchParams,
  fallback = 1,
) {
  const raw = searchParams.get("page");
  const page = raw ? Number.parseInt(raw, 10) : fallback;
  return Number.isFinite(page) && page > 0 ? page : fallback;
}

export function withUpdatedSearchParams(
  current: URLSearchParams,
  updates: Record<string, string | number | boolean | null | undefined>,
  options?: { resetPage?: boolean },
) {
  const next = new URLSearchParams(current);

  if (options?.resetPage) {
    next.delete("page");
  }

  for (const [key, value] of Object.entries(updates)) {
    if (value === null || value === undefined || value === "") {
      next.delete(key);
      continue;
    }

    next.set(key, String(value));
  }

  return next;
}
