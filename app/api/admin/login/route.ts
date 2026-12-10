import { NextResponse } from "next/server";

import { isAdminPassword } from "@/lib/auth";

/**
 * POST /api/admin/login
 *
 * Проверка пароля для экрана входа в админку. Пароль нигде не сохраняется
 * на сервере: клиент держит его в sessionStorage и отправляет в
 * заголовке x-admin-password при каждом изменении каталога.
 *
 * Задержка при неверном пароле замедляет перебор (на serverless-инстанс).
 */

export const dynamic = "force-dynamic";
export const runtime = "nodejs";

const NO_STORE = { "Cache-Control": "no-store" } as const;

export async function POST(request: Request) {
  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return NextResponse.json(
      { error: "Некорректный JSON в теле запроса." },
      { status: 400, headers: NO_STORE },
    );
  }

  const raw = (typeof body === "object" && body !== null ? body : {}) as Record<
    string,
    unknown
  >;
  const password = typeof raw.password === "string" ? raw.password : "";

  if (!isAdminPassword(password)) {
    await new Promise((resolve) => setTimeout(resolve, 400));
    return NextResponse.json(
      { error: "Неверный пароль." },
      { status: 401, headers: NO_STORE },
    );
  }

  return NextResponse.json({ ok: true }, { status: 200, headers: NO_STORE });
}
