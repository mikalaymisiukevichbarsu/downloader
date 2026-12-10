-- ============================================================
--  Downloader — Этап 1
--  Таблица каталога программ.
--  Где выполнять: Supabase → SQL Editor → New query → Run.
--  Скрипт идемпотентный: можно запускать повторно.
-- ============================================================

create table if not exists public.apps (
  id             uuid        primary key default gen_random_uuid(),
  name           text        not null
                             check (char_length(btrim(name)) between 2 and 120),
  url            text        not null
                             check (url ~* '^https?://' and char_length(url) <= 2048),
  installer_type text        not null default 'NSIS'
                             check (installer_type in ('NSIS', 'InnoSetup', 'MSI', 'Custom')),
  silent_args    text        not null default ''
                             check (char_length(silent_args) <= 500),
  category       text        not null default 'Прочее'
                             check (char_length(btrim(category)) between 1 and 60),
  created_at     timestamptz not null default now(),

  -- Одна и та же ссылка не может быть добавлена дважды
  constraint apps_url_key unique (url)
);

comment on table  public.apps              is 'Каталог программ для WPF-установщика';
comment on column public.apps.url          is 'Прямая ссылка на .exe/.msi (редиректы допустимы, их разрешает HttpClient)';
comment on column public.apps.silent_args  is 'Аргументы тихой установки. {INSTALLDIR} заменяется на <выбранный диск>\<name> в Этапе 4';
comment on column public.apps.installer_type is 'NSIS | InnoSetup | MSI | Custom — определяет способ подстановки каталога установки';
comment on column public.apps.category       is 'Логический блок в установщике: «Архиваторы», «Браузеры», «Разработка»…';

-- Быстрая сортировка списка в админке и в /api/run
create index if not exists apps_created_at_idx on public.apps (created_at);
create index if not exists apps_category_idx   on public.apps (category);

-- ------------------------------------------------------------
-- Безопасность.
-- Все запросы идут ТОЛЬКО с сервера Next.js через service_role key,
-- который обходит RLS. RLS включён и политик нет => anon-ключ
-- (если он когда-нибудь утечёт в браузер) не прочитает и не изменит ничего.
-- ------------------------------------------------------------
alter table public.apps enable row level security;

-- Явные права для service_role.
-- В части проектов таблица создаётся без default privileges, и тогда PostgREST
-- отвечает 403 "permission denied for table apps" (код 42501), даже с secret key.
grant usage on schema public to service_role;
grant select, insert, update, delete on public.apps to service_role;

-- ------------------------------------------------------------
-- Тестовые программы (Этап 1)
-- Ссылки проверены: обе отдают 302 на GitHub Releases и реальный файл.
-- Версия зашита в URL, поэтому при выходе новой версии просто обнови
-- строку в админке (или этим SQL). Для 7-Zip формат:
--   https://www.7-zip.org/a/7z<версия без точки>-x64.exe
-- ------------------------------------------------------------
insert into public.apps (name, url, installer_type, silent_args, category) values
  (
    '7-Zip',
    'https://www.7-zip.org/a/7z2606-x64.exe',
    'NSIS',
    '/S /D={INSTALLDIR}',
    'Архиваторы'
  ),
  (
    'Notepad++',
    'https://github.com/notepad-plus-plus/notepad-plus-plus/releases/download/v8.9.9.1/npp.8.9.9.1.Installer.x64.exe',
    'NSIS',
    '/S /D={INSTALLDIR}',
    'Разработка'
  )
on conflict (url) do nothing;

-- Проверка
select category, id, name, installer_type, silent_args, created_at
from public.apps
order by category, created_at;
