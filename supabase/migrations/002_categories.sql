-- ============================================================
--  Downloader — Этап 4
--  Логические блоки (разделы) для программ.
--  Где выполнять: Supabase → SQL Editor → New query → Run.
--  Скрипт идемпотентный: можно запускать повторно.
-- ============================================================

alter table public.apps
  add column if not exists category text not null default 'Прочее';

comment on column public.apps.category is
  'Логический блок в установщике: «Архиваторы», «Браузеры», «Разработка»… Пустое значение недопустимо';

-- Ограничение длины ставим отдельно: add column if not exists не умеет
-- добавлять constraint вместе с колонкой.
do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'apps_category_len'
  ) then
    alter table public.apps
      add constraint apps_category_len
      check (char_length(btrim(category)) between 1 and 60);
  end if;
end
$$;

-- Индекс: админка и установщик группируют программы по разделам.
create index if not exists apps_category_idx on public.apps (category);

-- ------------------------------------------------------------
-- Разложить тестовые программы по разделам.
-- ------------------------------------------------------------
update public.apps set category = 'Архиваторы' where lower(btrim(name)) = '7-zip';
update public.apps set category = 'Разработка' where btrim(name) ilike 'notepad++%';

-- Проверка
select category, name, installer_type
from public.apps
order by category, name;
