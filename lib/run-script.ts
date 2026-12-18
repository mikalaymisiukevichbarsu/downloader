import { readFileSync } from "node:fs";
import path from "node:path";

import type { AppRecord } from "@/types/app";

/**
 * Сборка PowerShell-скрипта для /run.
 *
 * Шаблон лежит в lib/runner.ps1 — так его удобно читать, править и проверять
 * глазами, а не собирать из строк в TypeScript. Данные каталога вставляются
 * в base64: JSON не ломает ни кавычки, ни кодировку при передаче в PowerShell.
 */
const APPS_PLACEHOLDER = "__APPS_JSON_B64__";
const ERROR_PLACEHOLDER = "__ERROR_B64__";
const SERVER_URL_PLACEHOLDER = "__SERVER_URL__";
const CHECK_MODE_PLACEHOLDER = "__CHECK_MODE__";

const TEMPLATE_PATH = path.join(process.cwd(), "lib", "runner.ps1");

function loadTemplate(): string {
  // Читаем каждый раз: файл маленький, а кеш в dev-режиме усложняет правки.
  return readFileSync(TEMPLATE_PATH, "utf8");
}

function toBase64Utf8(value: string): string {
  return Buffer.from(value, "utf8").toString("base64");
}

/** Поля, которые реально нужны установщику — лишнее не гоняем пользователю. */
function toPayload(apps: AppRecord[]) {
  return apps.map((app) => ({
    name: app.name,
    url: app.url,
    installer_type: app.installer_type,
    silent_args: app.silent_args,
    category: app.category,
  }));
}

export type RunnerScriptOptions = {
  apps: AppRecord[];
  /** Текст ошибки для окна: каталог не загрузился и т.п. */
  error?: string | null;
  /** Полный адрес /run — нужен кнопке «Запустить от администратора». */
  serverUrl?: string | null;
  /** Режим проверки: окно показывает план установки, но ничего не выполняет. */
  checkMode?: boolean;
};

export function buildRunnerScript({
  apps,
  error,
  serverUrl,
  checkMode,
}: RunnerScriptOptions): string {
  const json = JSON.stringify(toPayload(apps));

  return loadTemplate()
    .replace(APPS_PLACEHOLDER, toBase64Utf8(json))
    .replace(ERROR_PLACEHOLDER, error ? toBase64Utf8(error) : "")
    .replace(SERVER_URL_PLACEHOLDER, (serverUrl ?? "").replace(/'/g, ""))
    .replace(CHECK_MODE_PLACEHOLDER, checkMode ? "1" : "0");
}
