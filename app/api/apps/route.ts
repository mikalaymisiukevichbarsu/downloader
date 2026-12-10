import { NextResponse } from "next/server";

import { isAdminRequest } from "@/lib/auth";
import {
  APP_COLUMNS,
  MISSING_CATEGORY_HINT,
  isMissingColumnError,
  normalizeAppRow,
  normalizeAppRows,
  normalizeCategory,
} from "@/lib/apps";
import { APPS_TABLE, getSupabaseAdmin } from "@/lib/supabase";
import { isInstallerType, isUuid, type AppInput } from "@/types/app";

/**
 * /api/apps
 *
 *  GET    — публичный список программ (нужен админке и /api/run).
 *  POST   — добавить программу.   Требует заголовок x-admin-password.
 *  DELETE — удалить программу.    Требует заголовок x-admin-password.
 *           id передаётся как ?id=<uuid> (или в JSON-теле { "id": "..." }).
 *
 * Ответы всегда JSON. Ошибки: { "error": "<текст для человека>" }.
 */

export const dynamic = "force-dynamic";
export const runtime = "nodejs";

const NO_STORE = { "Cache-Control": "no-store" } as const;

type ValidationResult =
  | { ok: true; value: AppInput }
  | { ok: false; error: string };

function validateInput(body: unknown): ValidationResult {
  if (typeof body !== "object" || body === null || Array.isArray(body)) {
    return { ok: false, error: "Тело запроса должно быть JSON-объектом." };
  }

  const raw = body as Record<string, unknown>;

  const name = typeof raw.name === "string" ? raw.name.trim() : "";
  if (name.length < 2 || name.length > 120) {
    return { ok: false, error: "Название: от 2 до 120 символов." };
  }

  const url = typeof raw.url === "string" ? raw.url.trim() : "";
  if (!/^https?:\/\/\S+$/i.test(url)) {
    return { ok: false, error: "URL должен начинаться с http:// или https://" };
  }
  if (url.length > 2048) {
    return { ok: false, error: "URL слишком длинный (максимум 2048 символов)." };
  }

  const installerType =
    typeof raw.installer_type === "string" ? raw.installer_type.trim() : "";
  if (!isInstallerType(installerType)) {
    return {
      ok: false,
      error: "Тип установщика должен быть одним из: NSIS, InnoSetup, MSI, Custom.",
    };
  }

  const silentArgs =
    typeof raw.silent_args === "string" ? raw.silent_args.trim() : "";
  if (silentArgs.length > 500) {
    return { ok: false, error: "Аргументы установки: максимум 500 символов." };
  }

  // Раздел необязателен: пустое значение превращается в «Прочее».
  const category = normalizeCategory(raw.category);
  if (category.length > 60) {
    return { ok: false, error: "Раздел: максимум 60 символов." };
  }

  return {
    ok: true,
    value: {
      name,
      url,
      installer_type: installerType,
      silent_args: silentArgs,
      category,
    },
  };
}

function unauthorized() {
  return NextResponse.json(
    { error: "Неверный или отсутствующий пароль администратора." },
    { status: 401, headers: NO_STORE },
  );
}

function serverError(message: string) {
  return NextResponse.json({ error: message }, { status: 500, headers: NO_STORE });
}

/* ------------------------------------------------------------------ GET */

export async function GET() {
  try {
    const supabase = getSupabaseAdmin();

    const { data, error } = await supabase
      .from(APPS_TABLE)
      .select(APP_COLUMNS)
      .order("created_at", { ascending: true });

    if (error) return serverError(error.message);

    // Сортировку по разделам делает клиент: так список не зависит от collation базы.
    return NextResponse.json(
      { apps: normalizeAppRows(data) },
      { status: 200, headers: NO_STORE },
    );
  } catch (error) {
    return serverError(
      error instanceof Error ? error.message : "Не удалось получить список программ.",
    );
  }
}

/* ----------------------------------------------------------------- POST */

export async function POST(request: Request) {
  if (!isAdminRequest(request)) return unauthorized();

  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return NextResponse.json(
      { error: "Некорректный JSON в теле запроса." },
      { status: 400, headers: NO_STORE },
    );
  }

  const parsed = validateInput(body);
  if (!parsed.ok) {
    return NextResponse.json(
      { error: parsed.error },
      { status: 400, headers: NO_STORE },
    );
  }

  try {
    const supabase = getSupabaseAdmin();

    const { data, error } = await supabase
      .from(APPS_TABLE)
      .insert(parsed.value)
      .select(APP_COLUMNS)
      .single();

    if (error) {
      // 23505 = unique_violation по apps_url_key
      if (error.code === "23505") {
        return NextResponse.json(
          { error: "Программа с такой ссылкой уже есть в каталоге." },
          { status: 409, headers: NO_STORE },
        );
      }
      // 42703 = колонки category ещё нет: подсказываем, что сделать.
      if (isMissingColumnError(error)) {
        return NextResponse.json(
          { error: MISSING_CATEGORY_HINT },
          { status: 400, headers: NO_STORE },
        );
      }
      return serverError(error.message);
    }

    return NextResponse.json(
      { app: normalizeAppRow(data as Record<string, unknown>) },
      { status: 201, headers: NO_STORE },
    );
  } catch (error) {
    return serverError(
      error instanceof Error ? error.message : "Не удалось добавить программу.",
    );
  }
}

/* --------------------------------------------------------------- DELETE */

async function readTargetId(request: Request): Promise<string | null> {
  const fromQuery = new URL(request.url).searchParams.get("id");
  if (fromQuery) return fromQuery.trim();

  // Резервный вариант: id в JSON-теле.
  let text = "";
  try {
    text = (await request.text()).trim();
  } catch {
    return null;
  }
  if (!text) return null;

  try {
    const parsed: unknown = JSON.parse(text);
    if (typeof parsed === "object" && parsed !== null) {
      const id = (parsed as Record<string, unknown>).id;
      if (typeof id === "string") return id.trim();
    }
  } catch {
    return null;
  }

  return null;
}

export async function DELETE(request: Request) {
  if (!isAdminRequest(request)) return unauthorized();

  const id = await readTargetId(request);
  if (!id || !isUuid(id)) {
    return NextResponse.json(
      { error: "Нужен корректный id программы (?id=<uuid>)." },
      { status: 400, headers: NO_STORE },
    );
  }

  try {
    const supabase = getSupabaseAdmin();

    const { data, error } = await supabase
      .from(APPS_TABLE)
      .delete()
      .eq("id", id)
      .select("id,name")
      .maybeSingle();

    if (error) return serverError(error.message);

    if (!data) {
      return NextResponse.json(
        { error: "Программа с таким id не найдена." },
        { status: 404, headers: NO_STORE },
      );
    }

    return NextResponse.json(
      { deleted: data },
      { status: 200, headers: NO_STORE },
    );
  } catch (error) {
    return serverError(
      error instanceof Error ? error.message : "Не удалось удалить программу.",
    );
  }
}
