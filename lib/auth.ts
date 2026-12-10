import { timingSafeEqual } from "node:crypto";

/**
 * Сравнение пароля за постоянное время, чтобы его нельзя было
 * подобрать по времени ответа.
 */
export function isAdminPassword(provided: string | null | undefined): boolean {
  const expected = process.env.ADMIN_PASSWORD;

  // Если пароль не сконфигурирован — запрещаем всё (fail closed).
  if (!expected || !provided) return false;

  const a = Buffer.from(provided, "utf8");
  const b = Buffer.from(expected, "utf8");

  // timingSafeEqual требует одинаковой длины.
  if (a.length !== b.length) return false;

  return timingSafeEqual(a, b);
}

/** Проверка пароля администратора из заголовка `x-admin-password`. */
export function isAdminRequest(request: Request): boolean {
  return isAdminPassword(request.headers.get("x-admin-password"));
}

export const ADMIN_HEADER = "x-admin-password";
