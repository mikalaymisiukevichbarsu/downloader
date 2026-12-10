"use client";

import Link from "next/link";
import { useEffect, useState } from "react";
import styles from "./page.module.css";

const FALLBACK_COMMAND = 'irm "https://your-domain.vercel.app/run" | iex';

export default function HomePage() {
  const [command, setCommand] = useState(FALLBACK_COMMAND);
  const [copied, setCopied] = useState(false);

  useEffect(() => {
    setCommand(`irm "${window.location.origin}/run" | iex`);
  }, []);

  async function copyCommand() {
    try {
      await navigator.clipboard.writeText(command);
    } catch {
      const area = document.createElement("textarea");
      area.value = command;
      area.setAttribute("readonly", "");
      area.style.position = "fixed";
      area.style.opacity = "0";
      document.body.appendChild(area);
      area.select();
      document.execCommand("copy");
      document.body.removeChild(area);
    }

    setCopied(true);
    window.setTimeout(() => setCopied(false), 1600);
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
            onClick={copyCommand}
            className={`${styles.copyButton} ${copied ? styles.copied : ""}`}
          >
            {copied ? "Скопировано" : "Копировать"}
          </button>
        </div>

        <p className={styles.hint}>
          Запустите в PowerShell — откроется окно выбора программ и диска. Если PowerShell
          блокирует выполнение, добавьте <code>-ExecutionPolicy Bypass</code> в команду.
        </p>
      </section>

      <nav className={styles.footer}>
        <Link className={styles.link} href="/admin">
          Панель управления →
        </Link>
      </nav>
    </main>
  );
}
