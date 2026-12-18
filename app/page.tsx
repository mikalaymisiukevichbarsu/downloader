"use client";

import Link from "next/link";
import { useEffect, useState } from "react";
import styles from "./page.module.css";

const FALLBACK_COMMAND = 'irm "https://your-domain.vercel.app/run" | iex';
const FALLBACK_CHECK_COMMAND = 'irm "https://your-domain.vercel.app/run?check=1" | iex';

export default function HomePage() {
  const [command, setCommand] = useState(FALLBACK_COMMAND);
  const [checkCommand, setCheckCommand] = useState(FALLBACK_CHECK_COMMAND);
  const [copied, setCopied] = useState<"main" | "check" | null>(null);

  useEffect(() => {
    setCommand(`irm "${window.location.origin}/run" | iex`);
    setCheckCommand(`irm "${window.location.origin}/run?check=1" | iex`);
  }, []);

  async function copyText(text: string) {
    try {
      await navigator.clipboard.writeText(text);
    } catch {
      const area = document.createElement("textarea");
      area.value = text;
      area.setAttribute("readonly", "");
      area.style.position = "fixed";
      area.style.opacity = "0";
      document.body.appendChild(area);
      area.select();
      document.execCommand("copy");
      document.body.removeChild(area);
    }
  }

  async function copyCommand(which: "main" | "check") {
    await copyText(which === "main" ? command : checkCommand);
    setCopied(which);
    window.setTimeout(() => setCopied(null), 1600);
  }

  return (
    <main className={styles.page}>
      <div className={styles.hero}>
        <h1 className={styles.title}>Downloader</h1>
        <p className={styles.subtitle}>
          Пакетная установка программ на Windows: отметьте нужное в графическом окне и
          укажите диск — всё остальное скрипт сделает сам.
        </p>
      </div>

      <section className={styles.card}>
        <p className={styles.cardLabel}>Команда для PowerShell</p>

        <div className={styles.commandRow}>
          <div className={styles.command}>
            <code>{command}</code>
          </div>
          <button
            type="button"
            onClick={() => copyCommand("main")}
            className={`${styles.copyButton} ${copied === "main" ? styles.copied : ""}`}
          >
            {copied === "main" ? "Скопировано" : "Копировать"}
          </button>
        </div>

        <p className={styles.hint}>
          Запустите в PowerShell — откроется окно выбора программ и диска. Если PowerShell
          блокирует выполнение, добавьте <code>-ExecutionPolicy Bypass</code> в команду.
        </p>

        <div className={styles.checkSection}>
          <p className={styles.cardLabel}>Режим проверки — ничего не устанавливает</p>

          <div className={styles.commandRow}>
            <div className={styles.command}>
              <code>{checkCommand}</code>
            </div>
            <button
              type="button"
              onClick={() => copyCommand("check")}
              className={`${styles.copyButton} ${copied === "check" ? styles.copied : ""}`}
            >
              {copied === "check" ? "Скопировано" : "Копировать"}
            </button>
          </div>

          <p className={styles.hint}>
            То же окно, но вместо установки — отчёт: доступность ссылок, аргументы тихой
            установки, место на диске и команда, которая была бы запущена.
          </p>
        </div>
      </section>

      <nav className={styles.footer}>
        <Link className={styles.link} href="/admin">
          Панель управления →
        </Link>
      </nav>
    </main>
  );
}
