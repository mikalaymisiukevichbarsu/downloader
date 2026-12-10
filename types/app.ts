export const INSTALLER_TYPES = ["NSIS", "InnoSetup", "MSI", "Custom"] as const;

export type InstallerType = (typeof INSTALLER_TYPES)[number];

/** Значение раздела по умолчанию: программы без явного блока. */
export const DEFAULT_CATEGORY = "Прочее";

/** Строка таблицы public.apps */
export interface AppRecord {
  id: string;
  name: string;
  url: string;
  installer_type: InstallerType;
  silent_args: string;
  /** Логический блок в установщике: «Архиваторы», «Браузеры»… */
  category: string;
  created_at: string;
}

/** Тело POST /api/apps */
export type AppInput = Omit<AppRecord, "id" | "created_at">;

export function isInstallerType(value: string): value is InstallerType {
  return (INSTALLER_TYPES as readonly string[]).includes(value);
}

const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

export function isUuid(value: string): boolean {
  return UUID_RE.test(value);
}
