import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "Downloader — пакетная установка программ",
  description: "Админ-панель каталога программ и раздача PowerShell-установщика.",
  robots: { index: false, follow: false },
};

export default function RootLayout({
  children,
}: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="ru">
      <body>{children}</body>
    </html>
  );
}
