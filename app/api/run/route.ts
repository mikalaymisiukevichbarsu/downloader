import { NextResponse } from "next/server";

import { APP_COLUMNS, normalizeAppRows } from "@/lib/apps";
import { buildRunnerScript } from "@/lib/run-script";
import { APPS_TABLE, getSupabaseAdmin } from "@/lib/supabase";
import type { AppRecord } from "@/types/app";

export const dynamic = "force-dynamic";
export const runtime = "nodejs";

/**
 * GET /run (rewrite) → PowerShell-скрипт с текущим каталогом.
 *
 * Отдаём обычный текст: пользователь получает его через
 *   irm "https://<домен>/run" | iex
 * и не сохраняет ничего на диск.
 */
const SCRIPT_HEADERS = {
  "Content-Type": "text/plain; charset=utf-8",
  "Cache-Control": "no-store, no-cache, must-revalidate, max-age=0",
  "X-Content-Type-Options": "nosniff",
};

export async function GET(request: Request) {
  let apps: AppRecord[] = [];
  let error: string | null = null;

  const host =
    request.headers.get("x-forwarded-host") ?? request.headers.get("host") ?? "";
  const proto =
    request.headers.get("x-forwarded-proto") ??
    (host.startsWith("localhost") || host.startsWith("127.") ? "http" : "https");
  const serverUrl = host ? `${proto}://${host}/run` : "";

  // ?check=1 (или ?dry=1) — режим проверки: окно без скачивания и установки.
  const checkParam =
    new URL(request.url).searchParams.get("check") ??
    new URL(request.url).searchParams.get("dry");
  const checkMode =
    checkParam !== null && checkParam !== "0" && checkParam !== "false";

  try {
    const { data, error: supabaseError } = await getSupabaseAdmin()
      .from(APPS_TABLE)
      .select(APP_COLUMNS)
      .order("created_at", { ascending: true });

    if (supabaseError) {
      throw new Error(supabaseError.message);
    }

    apps = normalizeAppRows(data);
  } catch (cause) {
    // Скрипт всё равно отдаём: пользователь увидит понятное окно с ошибкой,
    // а не «красный текст» от Invoke-RestMethod.
    const detail = cause instanceof Error ? cause.message : String(cause);
    console.error("GET /api/run: не удалось загрузить каталог", detail);
    error = `Не удалось загрузить каталог программ с сервера.\n\n${detail}`;
  }

  return new NextResponse(buildRunnerScript({ apps, error, serverUrl, checkMode }), {
    status: 200,
    headers: SCRIPT_HEADERS,
  });
}
