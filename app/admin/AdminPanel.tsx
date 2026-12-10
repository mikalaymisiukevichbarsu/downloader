"use client";

import {
  Fragment,
  useCallback,
  useEffect,
  useMemo,
  useState,
  type FormEvent,
} from "react";

import { groupByCategory } from "@/lib/apps";
import {
  DEFAULT_CATEGORY,
  INSTALLER_TYPES,
  type AppRecord,
  type InstallerType,
} from "@/types/app";
import styles from "./admin.module.css";

const PASSWORD_STORAGE_KEY = "downloader.admin.password";


/** Аргументы по умолчанию для каждого типа установщика. */
const DEFAULT_ARGS: Record<InstallerType, string> = {
  NSIS: "/S /D={INSTALLDIR}",
  InnoSetup: "/VERYSILENT /NORESTART /DIR={INSTALLDIR}",
  MSI: "/qn /norestart INSTALLDIR={INSTALLDIR}",
  Custom: "",
};

const DATE_FORMAT = new Intl.DateTimeFormat("ru-RU", {
  day: "2-digit",
  month: "2-digit",
  year: "numeric",
  hour: "2-digit",
  minute: "2-digit",
});

type Phase = "boot" | "login" | "ready";

type Notice = { kind: "error" | "success"; text: string } | null;

type ApiError = { error?: string };

async function readJson<T>(response: Response): Promise<T | null> {
  try {
    return (await response.json()) as T;
  } catch {
    return null;
  }
}

function plural(count: number, one: string, few: string, many: string): string {
  const mod10 = count % 10;
  const mod100 = count % 100;
  if (mod10 === 1 && mod100 !== 11) return one;
  if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return few;
  return many;
}

export default function AdminPanel() {
  const [phase, setPhase] = useState<Phase>("boot");
  const [password, setPassword] = useState("");
  const [apps, setApps] = useState<AppRecord[]>([]);
  const [loading, setLoading] = useState(false);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState<Notice>(null);

  // Форма добавления
  const [name, setName] = useState("");
  const [url, setUrl] = useState("");
  const [category, setCategory] = useState("");
  const [installerType, setInstallerType] = useState<InstallerType>("NSIS");
  const [silentArgs, setSilentArgs] = useState<string>(DEFAULT_ARGS.NSIS);
  const [argsTouched, setArgsTouched] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [deletingId, setDeletingId] = useState<string | null>(null);

  // Готовые разделы для подсказки в поле «Раздел».
  const knownCategories = useMemo(
    () => [...new Set(apps.map((app) => app.category))].sort((a, b) => a.localeCompare(b, "ru")),
    [apps],
  );

  const groups = useMemo(() => groupByCategory(apps), [apps]);

  /* ------------------------------------------------------------ данные */

  const loadApps = useCallback(async () => {
    setLoading(true);
    try {
      const response = await fetch("/api/apps", { cache: "no-store" });
      const data = await readJson<{ apps?: AppRecord[] } & ApiError>(response);

      if (!response.ok || !data) {
        setNotice({
          kind: "error",
          text: data?.error ?? `Не удалось загрузить каталог (${response.status}).`,
        });
        return;
      }
      setApps(data.apps ?? []);
    } catch {
      setNotice({ kind: "error", text: "Нет связи с сервером." });
    } finally {
      setLoading(false);
    }
  }, []);

  const verifyPassword = useCallback(async (candidate: string) => {
    try {
      const response = await fetch("/api/admin/login", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ password: candidate }),
      });
      return response.ok;
    } catch {
      return false;
    }
  }, []);

  /* ------------------------------------------------------------ сессия */

  useEffect(() => {
    let cancelled = false;


    const saved = sessionStorage.getItem(PASSWORD_STORAGE_KEY) ?? "";

    if (!saved) {
      setPhase("login");
      return;
    }

    void (async () => {
      const valid = await verifyPassword(saved);
      if (cancelled) return;

      if (!valid) {
        sessionStorage.removeItem(PASSWORD_STORAGE_KEY);
        setPhase("login");
        return;
      }

      setPassword(saved);
      setPhase("ready");
      await loadApps();
    })();

    return () => {
      cancelled = true;
    };
  }, [loadApps, verifyPassword]);

  async function handleLogin(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setBusy(true);
    setNotice(null);

    const valid = await verifyPassword(password);
    setBusy(false);

    if (!valid) {
      setNotice({ kind: "error", text: "Неверный пароль." });
      return;
    }

    sessionStorage.setItem(PASSWORD_STORAGE_KEY, password);
    setPhase("ready");
    await loadApps();
  }

  function handleLogout() {
    sessionStorage.removeItem(PASSWORD_STORAGE_KEY);
    setApps([]);
    setPassword("");
    setNotice(null);
    setPhase("login");
  }

  /* ------------------------------------------------------------ изменение */

  async function handleCreate(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();

    if (!name.trim() || !url.trim()) {
      setNotice({ kind: "error", text: "Заполни название и ссылку." });
      return;
    }

    setSubmitting(true);
    setNotice(null);

    try {
      const response = await fetch("/api/apps", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "x-admin-password": password,
        },
        body: JSON.stringify({
          name: name.trim(),
          url: url.trim(),
          installer_type: installerType,
          silent_args: silentArgs.trim(),
          category: category.trim(),
        }),
      });
      const data = await readJson<{ app?: AppRecord } & ApiError>(response);

      if (response.status === 401) {
        handleLogout();
        setNotice({ kind: "error", text: "Пароль больше не действует — войди заново." });
        return;
      }

      if (!response.ok || !data?.app) {
        setNotice({
          kind: "error",
          text: data?.error ?? `Не удалось добавить программу (${response.status}).`,
        });
        return;
      }

      setApps((prev) => [...prev, data.app as AppRecord]);
      setName("");
      setUrl("");
      setSilentArgs(DEFAULT_ARGS[installerType]);
      setArgsTouched(false);
      setNotice({ kind: "success", text: `«${data.app.name}» добавлена в каталог.` });
    } catch {
      setNotice({ kind: "error", text: "Нет связи с сервером." });
    } finally {
      setSubmitting(false);
    }
  }

  async function handleDelete(app: AppRecord) {
    const confirmed = window.confirm(
      `Удалить «${app.name}» из каталога? Действие нельзя отменить.`,
    );
    if (!confirmed) return;

    setDeletingId(app.id);
    setNotice(null);

    try {
      const response = await fetch(
        `/api/apps?id=${encodeURIComponent(app.id)}`,
        { method: "DELETE", headers: { "x-admin-password": password } },
      );
      const data = await readJson<ApiError>(response);

      if (response.status === 401) {
        handleLogout();
        setNotice({ kind: "error", text: "Пароль больше не действует — войди заново." });
        return;
      }

      if (!response.ok) {
        setNotice({
          kind: "error",
          text: data?.error ?? `Не удалось удалить программу (${response.status}).`,
        });
        return;
      }

      setApps((prev) => prev.filter((item) => item.id !== app.id));
      setNotice({ kind: "success", text: `«${app.name}» удалена.` });
    } catch {
      setNotice({ kind: "error", text: "Нет связи с сервером." });
    } finally {
      setDeletingId(null);
    }
  }

  function handleTypeChange(next: InstallerType) {
    if (!argsTouched) setSilentArgs(DEFAULT_ARGS[next]);
    setInstallerType(next);
  }

  /* ------------------------------------------------------------ разметка */

  if (phase === "boot") {
    return (
      <main className={styles.page}>
        <div className={styles.centered}>
          <p className={styles.muted}>Проверка доступа…</p>
        </div>
      </main>
    );
  }

  if (phase === "login") {
    return (
      <main className={styles.page}>
        <form className={styles.loginCard} onSubmit={handleLogin}>
          <h1 className={styles.loginTitle}>Админ-панель</h1>

          <label className={styles.label} htmlFor="admin-password">
            Пароль
          </label>
          <input
            id="admin-password"
            className={styles.input}
            type="password"
            autoComplete="current-password"
            autoFocus
            value={password}
            onChange={(event) => setPassword(event.target.value)}
            placeholder="••••••••"
          />

          {notice ? (
            <p className={notice.kind === "error" ? styles.error : styles.success}>
              {notice.text}
            </p>
          ) : null}

          <button
            className={styles.primaryButton}
            type="submit"
            disabled={busy || password.length === 0}
          >
            {busy ? "Проверка…" : "Войти"}
          </button>
        </form>
      </main>
    );
  }

  return (
    <main className={styles.page}>
      <header className={styles.header}>
        <div>
          <h1 className={styles.title}>Каталог программ</h1>
          <p className={styles.sub}>
            {loading && apps.length === 0
              ? "Загрузка каталога…"
              : `${apps.length} ${plural(
                  apps.length,
                  "программа",
                  "программы",
                  "программ",
                )} в базе Supabase · ${groups.length} ${plural(
                  groups.length,
                  "раздел",
                  "раздела",
                  "разделов",
                )}`}
            {loading && apps.length > 0 ? " · обновление…" : ""}
          </p>
        </div>
        <div className={styles.headerActions}>
          <button
            className={styles.ghostButton}
            type="button"
            onClick={() => void loadApps()}
            disabled={loading}
          >
            Обновить
          </button>
          <button
            className={styles.ghostButton}
            type="button"
            onClick={handleLogout}
          >
            Выйти
          </button>
        </div>
      </header>

      {notice ? (
        <p className={notice.kind === "error" ? styles.error : styles.success}>
          {notice.text}
        </p>
      ) : null}

      <section className={styles.card}>
        <h2 className={styles.cardTitle}>Добавить программу</h2>

        <form className={styles.form} onSubmit={handleCreate}>
          <div className={`${styles.field} ${styles.wide}`}>
            <label className={styles.label} htmlFor="app-name">
              Название
            </label>
            <input
              id="app-name"
              className={styles.input}
              value={name}
              onChange={(event) => setName(event.target.value)}
              placeholder="7-Zip"
              maxLength={120}
              required
            />
          </div>

          <div className={`${styles.field} ${styles.wide}`}>
            <label className={styles.label} htmlFor="app-url">
              Прямая ссылка на установщик
            </label>
            <input
              id="app-url"
              className={styles.input}
              type="url"
              value={url}
              onChange={(event) => setUrl(event.target.value)}
              placeholder="https://example.com/setup.exe"
              maxLength={2048}
              required
            />
            <span className={styles.fieldHint}>
              Редиректы (GitHub, Telegram, Discord) допустимы — скрипт идёт по
              ним вручную.
            </span>
          </div>

          <div className={styles.field}>
            <label className={styles.label} htmlFor="app-category">
              Раздел
            </label>
            <input
              id="app-category"
              className={styles.input}
              value={category}
              onChange={(event) => setCategory(event.target.value)}
              placeholder="Например: Браузеры"
              list="app-category-options"
              maxLength={60}
            />
            <datalist id="app-category-options">
              {knownCategories.map((item) => (
                <option key={item} value={item} />
              ))}
            </datalist>
            <span className={styles.fieldHint}>
              Программы одного раздела в установщике идут под общим заголовком.
              Пусто — раздел «{DEFAULT_CATEGORY}».
            </span>
          </div>

          <div className={styles.field}>
            <label className={styles.label} htmlFor="app-type">
              Тип установщика
            </label>
            <select
              id="app-type"
              className={styles.select}
              value={installerType}
              onChange={(event) =>
                handleTypeChange(event.target.value as InstallerType)
              }
            >
              {INSTALLER_TYPES.map((type) => (
                <option key={type} value={type}>
                  {type}
                </option>
              ))}
            </select>
          </div>

          <div className={`${styles.field} ${styles.wide}`}>
            <label className={styles.label} htmlFor="app-args">
              Аргументы тихой установки
            </label>
            <input
              id="app-args"
              className={`${styles.input} ${styles.mono}`}
              value={silentArgs}
              onChange={(event) => {
                setArgsTouched(true);
                setSilentArgs(event.target.value);
              }}
              placeholder="/S /D={INSTALLDIR}"
              maxLength={500}
              spellCheck={false}
            />
            <span className={styles.fieldHint}>
              <code>{"{INSTALLDIR}"}</code> заменится на выбранный диск и имя
              программы.
            </span>
          </div>

          <div className={`${styles.field} ${styles.actionsRow}`}>
            <button
              className={styles.primaryButton}
              type="submit"
              disabled={submitting}
            >
              {submitting ? "Добавление…" : "Добавить программу"}
            </button>
          </div>
        </form>
      </section>

      <section className={styles.card}>
        <h2 className={styles.cardTitle}>Программы в каталоге</h2>

        {apps.length === 0 && !loading ? (
          <p className={styles.empty}>
            Пока пусто. Добавь первую программу через форму выше.
          </p>
        ) : (
          <div className={styles.tableWrap}>
            <table className={styles.table}>
              <thead>
                <tr>
                  <th>Название</th>
                  <th>Тип</th>
                  <th>Ссылка</th>
                  <th>Аргументы</th>
                  <th>Добавлено</th>
                  <th className={styles.cellAction}>Действия</th>
                </tr>
              </thead>
              <tbody>
                {groups.map((group) => (
                  <Fragment key={group.category}>
                    <tr className={styles.groupRow}>
                      <td colSpan={6}>
                        <span className={styles.groupCell}>
                          <span className={styles.groupName}>{group.category}</span>
                          <span className={styles.groupCount}>
                            {group.apps.length}{" "}
                            {plural(
                              group.apps.length,
                              "программа",
                              "программы",
                              "программ",
                            )}
                          </span>
                        </span>
                      </td>
                    </tr>

                    {group.apps.map((app) => (
                      <tr key={app.id}>
                        <td className={styles.cellName}>{app.name}</td>
                        <td>
                          <span className={styles.badge}>{app.installer_type}</span>
                        </td>
                        <td>
                          <a
                            className={styles.link}
                            href={app.url}
                            target="_blank"
                            rel="noreferrer noopener"
                            title={app.url}
                          >
                            {app.url.replace(/^https?:\/\//i, "")}
                          </a>
                        </td>
                        <td>
                          <code className={styles.args}>
                            {app.silent_args || "—"}
                          </code>
                        </td>
                        <td className={styles.muted}>
                          {DATE_FORMAT.format(new Date(app.created_at))}
                        </td>
                        <td className={styles.cellAction}>
                          <button
                            className={styles.dangerButton}
                            type="button"
                            onClick={() => void handleDelete(app)}
                            disabled={deletingId === app.id}
                          >
                            {deletingId === app.id ? "Удаление…" : "Удалить"}
                          </button>
                        </td>
                      </tr>
                    ))}
                  </Fragment>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </section>
    </main>
  );
}
