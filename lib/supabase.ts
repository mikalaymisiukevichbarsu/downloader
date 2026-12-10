import { createClient, type SupabaseClient } from "@supabase/supabase-js";

/**
 * Серверный клиент Supabase (service_role).
 *
 * ВАЖНО: этот ключ обходит RLS и даёт полный доступ к базе.
 * Использовать только в server-side коде (route handlers, server actions).
 * Никогда не импортировать из клиентского компонента.
 *
 * Клиент создаётся лениво: во время `next build` модуль может быть
 * загружен без переменных окружения, и бросать ошибку на импорте нельзя.
 */
let adminClient: SupabaseClient | null = null;

export function getSupabaseAdmin(): SupabaseClient {
  if (adminClient) return adminClient;

  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY;

  if (!url || !serviceRoleKey) {
    throw new Error(
      "Supabase не настроен: задай NEXT_PUBLIC_SUPABASE_URL и SUPABASE_SERVICE_ROLE_KEY " +
        "(Secret key sb_secret_… или legacy service_role) в .env.local, " +
        "а на Vercel → Project → Settings → Environment Variables.",
    );
  }

  adminClient = createClient(url, serviceRoleKey, {
    auth: {
      persistSession: false,
      autoRefreshToken: false,
      detectSessionInUrl: false,
    },
    global: {
      // Не кэшировать ответы: каталог должен обновляться сразу после правки в админке.
      fetch: (input, init) =>
        fetch(input, { ...init, cache: "no-store" }),
    },
  });

  return adminClient;
}

export const APPS_TABLE = "apps";
