-- 004_fix_urbanvpn.sql
-- UrbanVPN: установщик не NSIS и отвергает ключ /S ошибкой «Invalid command line»
-- (жалоба тестировщика). Тихие ключи подтвердить не удалось, поэтому ставим
-- интерактивно: Custom без аргументов — установщик показывает собственное окно.
-- Применить в Supabase → SQL Editor после 003_seed_apps.sql.

update public.apps
   set installer_type = 'Custom',
       silent_args = ''
 where name = 'UrbanVPN';
