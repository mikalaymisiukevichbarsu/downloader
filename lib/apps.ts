import {
  DEFAULT_CATEGORY,
  isInstallerType,
  type AppRecord,
  type InstallerType,
} from "@/types/app";

/**
 * Общие правила чтения каталога.
 *
 * Строки приходят из PostgREST как есть, поэтому здесь они приводятся
 * к AppRecord: так админка и /run не зависят от того, что именно вернул Supabase.
 */

/** Колонки отдаём «звёздочкой»: если миграция 002 ещё не применена, запрос не падает. */
export const APP_COLUMNS = "*";

/** Подсказка на случай, если в базе нет колонки category. */
export const MISSING_CATEGORY_HINT =
  "В таблице apps нет колонки category. Выполни supabase/migrations/002_categories.sql в Supabase → SQL Editor, затем повтори.";

export function isMissingColumnError(error: unknown): boolean {
  return (
    typeof error === "object" &&
    error !== null &&
    (error as { code?: unknown }).code === "42703"
  );
}

export function normalizeCategory(value: unknown): string {
  if (typeof value !== "string") return DEFAULT_CATEGORY;
  const trimmed = value.trim();
  return trimmed.length > 0 ? trimmed : DEFAULT_CATEGORY;
}

/** Приводит строку таблицы к AppRecord, подставляя безопасные значения. */
export function normalizeAppRow(row: Record<string, unknown>): AppRecord {
  const type = typeof row.installer_type === "string" ? row.installer_type : "";

  return {
    id: String(row.id ?? ""),
    name: String(row.name ?? ""),
    url: String(row.url ?? ""),
    installer_type: (isInstallerType(type) ? type : "NSIS") as InstallerType,
    silent_args: typeof row.silent_args === "string" ? row.silent_args : "",
    category: normalizeCategory(row.category),
    created_at: String(row.created_at ?? ""),
  };
}

export function normalizeAppRows(rows: unknown): AppRecord[] {
  if (!Array.isArray(rows)) return [];
  return rows
    .filter((row): row is Record<string, unknown> => typeof row === "object" && row !== null)
    .map(normalizeAppRow);
}

/**
 * Группировка для админки: разделы по алфавиту (по-русски), внутри — порядок
 * из базы (по created_at).
 */
export function groupByCategory(apps: AppRecord[]): Array<{
  category: string;
  apps: AppRecord[];
}> {
  const groups = new Map<string, AppRecord[]>();

  for (const app of apps) {
    const list = groups.get(app.category);
    if (list) list.push(app);
    else groups.set(app.category, [app]);
  }

  return [...groups.entries()]
    .sort(([a], [b]) => a.localeCompare(b, "ru"))
    .map(([category, list]) => ({ category, apps: list }));
}
