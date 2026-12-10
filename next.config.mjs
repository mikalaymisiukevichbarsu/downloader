/** @type {import('next').NextConfig} */
const nextConfig = {
  poweredByHeader: false,
  reactStrictMode: true,

  // /run — короткая ссылка для пользователя: irm "https://<домен>/run" | iex.
  // На Vercel тот же рерайт продублирован в vercel.json (он срабатывает на edge
  // до Next.js), а здесь он нужен, чтобы /run работал и локально, и на next start.
  async rewrites() {
    return [{ source: "/run", destination: "/api/run" }];
  },

  // api/run читает lib/runner.ps1 с диска — на Vercel файл нужно явно включить
  // в бандл функции, иначе в проде его не будет.
  outputFileTracingIncludes: {
    "/api/run": ["./lib/runner.ps1"],
  },
};

export default nextConfig;
