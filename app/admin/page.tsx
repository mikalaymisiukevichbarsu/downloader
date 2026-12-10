import type { Metadata } from "next";

import AdminPanel from "./AdminPanel";

export const metadata: Metadata = {
  title: "Админ-панель — Downloader",
  robots: { index: false, follow: false, nocache: true },
};

export default function AdminPage() {
  return <AdminPanel />;
}
