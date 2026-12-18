-- 003_seed_apps.sql
-- Наполнение каталога программ: 37 записей из таблицы «Установленные программы (по блокам)».
-- Идемпотентно: повторный запуск ничего не дублирует (сверка по name).
--
-- Примечания:
--   * IntelliJ IDEA — с некоторых IP (в т.ч. РБ) JetBrains отдаёт 451; ссылка верна, но может не скачаться.
--   * HoYoPlay — ссылка подписанная (?trace_key=...), со временем перестанет работать: её надо обновлять
--     со страницы https://hoyoplay.hoyoverse.com/.
--   * Steam, Discord, Telegram, Viber, Spotify, Unity Hub, LDPlayer игнорируют каталог установки — ставятся по умолчанию.
--   * UrbanVPN — установщик не NSIS и отвергает /S («Invalid command line»); ставится интерактивно (Custom, без аргументов).
--   * {INSTALLDIR} скрипт заменяет на «<выбранный диск>\<название программы>».

begin;

insert into public.apps (name, url, installer_type, silent_args, category)
select v.name, v.url, v.installer_type, v.silent_args, v.category
from (values
  ('DeepSeek Harness', 'https://download.deepseek.com/desktop/dsh-latest-windows-x64.exe', 'Custom', '/S', 'Разработка'),
  ('Eclipse Temurin JDK 25', 'https://api.adoptium.net/v3/installer/latest/25/ga/windows/x64/jdk/hotspot/normal/eclipse', 'MSI', '/qn /norestart INSTALLDIR="{INSTALLDIR}"', 'Разработка'),
  ('Epic Games Launcher (Unreal Engine)', 'https://epicgames-download1.akamaized.net/Builds/UnrealEngineLauncher/Installers/Windows/EpicInstaller-20.3.3.msi', 'MSI', '/qn /norestart', 'Разработка'),
  ('Git', 'https://github.com/git-for-windows/git/releases/download/v2.56.1.windows.2/Git-2.56.1.2-64-bit.exe', 'InnoSetup', '/VERYSILENT /NORESTART /DIR="{INSTALLDIR}"', 'Разработка'),
  ('IntelliJ IDEA 2026.3.1', 'https://download.jetbrains.com/idea/idea-2026.3.1.exe', 'NSIS', '/S /D={INSTALLDIR}', 'Разработка'),
  ('Microsoft Visual Studio 2026', 'https://aka.ms/vs/stable/vs_community.exe', 'Custom', '--quiet --wait --norestart', 'Разработка'),
  ('Microsoft Visual Studio Code', 'https://update.code.visualstudio.com/latest/win32-x64/stable', 'InnoSetup', '/VERYSILENT /NORESTART /MERGETASKS=!runcode /DIR="{INSTALLDIR}"', 'Разработка'),
  ('MongoDB Server 8.0.11', 'https://fastdl.mongodb.org/windows/mongodb-windows-x86_64-8.0.11-signed.msi', 'MSI', '/qn /norestart INSTALLDIR="{INSTALLDIR}"', 'Разработка'),
  ('MySQL Installer 8.0.43', 'https://cdn.mysql.com/Downloads/MySQLInstaller/mysql-installer-community-8.0.43.0.msi', 'MSI', '/qn /norestart INSTALLDIR="{INSTALLDIR}"', 'Разработка'),
  ('Node.js 26.15', 'https://nodejs.org/dist/v26.15.0/node-v26.15.0-x64.msi', 'MSI', '/qn /norestart INSTALLDIR="{INSTALLDIR}"', 'Разработка'),
  ('Notepad++ 8.9.9.1', 'https://github.com/notepad-plus-plus/notepad-plus-plus/releases/download/v8.9.9.1/npp.8.9.9.1.Installer.x64.exe', 'NSIS', '/S /D={INSTALLDIR}', 'Разработка'),
  ('Python 3.14.2', 'https://www.python.org/ftp/python/3.14.2/python-3.14.2-amd64.exe', 'Custom', '/quiet InstallAllUsers=1 PrependPath=1 TargetDir="{INSTALLDIR}"', 'Разработка'),
  ('Sublime Text 4215', 'https://download.sublimetext.com/sublime_text_build_4215_x64_setup.exe', 'NSIS', '/S /D={INSTALLDIR}', 'Разработка'),
  ('Unity Hub', 'https://public-cdn.cloud.unity3d.com/hub/prod/UnityHubSetup-x64.exe', 'NSIS', '/S', 'Разработка'),
  ('Visual C++ Redistributable 2015-2022', 'https://aka.ms/vs/17/release/vc_redist.x64.exe', 'Custom', '/install /quiet /norestart', 'Разработка'),
  ('Vulkan SDK', 'https://sdk.lunarg.com/sdk/download/latest/windows/vulkan-sdk.exe', 'NSIS', '/S /D={INSTALLDIR}', 'Разработка'),
  ('ArtCraft Launcher 0.20.9', 'https://github.com/storytold/craft-launcher/releases/download/v0.20.9/artcraft-launcher-0.20.9-windows-x64.msi', 'MSI', '/qn /norestart', 'Игры и лаунчеры'),
  ('HoYoPlay 1.20.1', 'https://download-porter.hoyoverse.com/download-porter/2026/11/27/VYTpXlbWo8_1.20.1.392_1_0_hyp_hoyoverse_prod_202611031554_CDEphjwx.exe', 'Custom', '/S', 'Игры и лаунчеры'),
  ('LDPlayer 9', 'https://encdn.ldmnq.com/download/LDPlayer9.exe', 'NSIS', '/S', 'Игры и лаунчеры'),
  ('PineconeMC 11.1.2', 'https://github.com/ElyPrismLauncher/Launcher/releases/download/11.1.2/PineconeMC-Windows-MSVC-Setup-11.1.2.exe', 'NSIS', '/S /D={INSTALLDIR}', 'Игры и лаунчеры'),
  ('PrismLauncher 12.0.0', 'https://github.com/PrismLauncher/PrismLauncher/releases/download/12.0.0/PrismLauncher-Windows-MSVC-Setup-12.0.0.exe', 'NSIS', '/S /D={INSTALLDIR}', 'Игры и лаунчеры'),
  ('Steam', 'https://cdn.akamai.steamstatic.com/client/installer/SteamSetup.exe', 'NSIS', '/S', 'Игры и лаунчеры'),
  ('Google Chrome', 'https://dl.google.com/dl/chrome/install/googlechromestandaloneenterprise64.msi', 'MSI', '/qn /norestart', 'Браузеры'),
  ('Mozilla Firefox', 'https://download.mozilla.org/?product=firefox-latest-ssl&os=win64&lang=ru', 'Custom', '-ms', 'Браузеры'),
  ('Zen Browser', 'https://github.com/zen-browser/desktop/releases/download/1.26b/zen.installer.exe', 'NSIS', '/S /D={INSTALLDIR}', 'Браузеры'),
  ('Discord', 'https://stable.dl2.discordapp.net/distro/app/stable/win/x86/1.0.9059/DiscordSetup.exe', 'NSIS', '/S', 'Связь'),
  ('Telegram Desktop', 'https://telegram.org/dl/desktop/win64', 'InnoSetup', '/VERYSILENT /NORESTART', 'Связь'),
  ('Viber', 'https://download.cdn.viber.com/desktop/windows/ViberSetup.exe', 'NSIS', '/S', 'Связь'),
  ('OBS Studio 33.0.3', 'https://github.com/obsproject/obs-studio/releases/download/33.0.3/OBS-Studio-33.0.3-Windows-x64-Installer.exe', 'NSIS', '/S /D={INSTALLDIR}', 'Мультимедиа'),
  ('Spotify', 'https://download.scdn.co/SpotifySetup.exe', 'Custom', '/silent', 'Мультимедиа'),
  ('VLC media player 3.0.24', 'https://download.videolan.org/pub/videolan/vlc/3.0.24/win64/vlc-3.0.24-win64.exe', 'NSIS', '/S /D={INSTALLDIR}', 'Мультимедиа'),
  ('7-Zip 26.06', 'https://www.7-zip.org/a/7z2606-x64.exe', 'NSIS', '/S /D={INSTALLDIR}', 'Утилиты'),
  ('CPUID CPU-Z 2.17', 'https://download.cpuid.com/cpu-z/cpu-z_2.17-en.exe', 'NSIS', '/S /D={INSTALLDIR}', 'Утилиты'),
  ('draw.io 32.8.0', 'https://github.com/jgraph/drawio-desktop/releases/download/v32.8.0/draw.io-32.8.0-windows-installer.exe', 'NSIS', '/S /D={INSTALLDIR}', 'Утилиты'),
  ('Everything 1.4.1.1032', 'https://www.voidtools.com/Everything-1.4.1.1032.x64-Setup.exe', 'NSIS', '/S /D={INSTALLDIR}', 'Утилиты'),
  ('qBittorrent 5.3.1', 'https://github.com/qbittorrent/qBittorrent/releases/download/release-5.3.1/qbittorrent_5.3.1_x64_setup.exe', 'NSIS', '/S /D={INSTALLDIR}', 'Утилиты'),
  ('UrbanVPN', 'https://install.urban-vpn.com/UrbanVPN.exe', 'Custom', '', 'Утилиты')
) as v(name, url, installer_type, silent_args, category)
where not exists (
  select 1 from public.apps a where a.name = v.name
);

commit;
