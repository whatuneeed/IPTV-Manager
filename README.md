# IPTV Manager для OpenWrt v3.31

Скрипт для настройки IPTV на роутере OpenWrt с веб-админ панелью, встроенным HLS-плеером, EPG и расписанием обновлений.

> **v3.31** — полное удаление с роутера (админка / CLI) с подчисткой мусора.

## Возможности

### Плеер
- HLS-плеер с боковым списком каналов, поиском и EPG
- PiP, полноэкранный режим, catchup/архив
- В link mode M3U идёт через `/cgi-bin/playlist_proxy.cgi` (pipe wget→stdout, без записи на флешку) — без CORS-лотереи
- Локальный `hls.js` (CDN — только fallback)
- Горячие клавиши: ←/→ и ↑/↓ канал, пробел pause, **M** mute, **F** fullscreen

### LuCI
- Один пункт меню **IPTV Manager** (без подвкладок)
- Компактная шапка: статус, Админка | Плеер, старт/стоп, меню «⋯» со ссылками
- На **Обзоре**: «Скачать настройки» / «Восстановить»

### Плейлист
- Режим ссылки (по умолчанию): роутер помнит URL, `/playlist.m3u` отдаёт 302 — без копии на флешке
- Опционально: скачать M3U на роутер для локального списка каналов / merge
- Валидация URL, объединение плейлистов
- Авто-обнаружение EPG из заголовка плейлиста

### Безопасность
- Пароль на админку (HTTP Basic) + API токен (`X-API-Token`)
- Белый список IP, rate limiting (60 запросов/мин, блок 5 мин)
- Mutating API / backup / reset требуют auth, если заданы пароль или токен
- Плейлист/плеер/EPG остаются открытыми в LAN при пустых credentials

### Автоматизация
- Расписание автообновления плейлиста и EPG (procd scheduler; в link mode не качает)
- Telegram: только сервер up/down, ошибка апдейта, (опц.) link URL недоступен
- Обновление полного дерева модулей через `install.sh`
- Автозапуск при старте роутера

### Хранение
- Link mode: на роутере только URL в conf; M3U/EPG не кешируются
- Опциональный кеш EPG в RAM (`/tmp/iptv-epg.xml.gz`) при `EPG_CACHE=1`
- Код: `/usr/share/iptv-manager/`, конфиги: `/etc/iptv/`

## Для себя через месяц

| Что | Как |
|-----|-----|
| Link mode | В плейлисте/EPG галка «Не скачивать на роутер» → 302 с роутера на источник |
| URL проектора | `http://ROUTER:8082/playlist.m3u` и `…/epg.xml` |
| Смотреть в LuCI/браузере | Вкладка Плеер → proxy CGI (CORS не мешает) |
| Обновить | Обзор/Настройки → «Обновить», или `sh install.sh --non-interactive --update` |
| Бэкап | Обзор → «Скачать настройки» / «Восстановить» (только `/etc/iptv`) |
| Что **не** на роутере | В link mode сам M3U и EPG — только URL в conf |

### Smoke после апдейта
1. Update → LuCI Services → IPTV Manager открывается  
2. `/playlist.m3u` и `/epg.xml` → 302 в link mode  
3. Плеер в LuCI показывает каналы  
4. Проектор играет с `http://ROUTER:8082/playlist.m3u`

## Требования

- **OpenWrt**: 21.x или новее
- **Свободный порт**: 8082 (настраивается в `defaults.conf`)
- **Интернет**: для загрузки плейлиста и EPG
- Зависимости пакета: `uhttpd`, `gzip`, `wget-ssl`, `busybox`

## Архитектура

```
luci-app-iptv-manager/root/usr/share/iptv-manager/
├── IPTV-Manager.sh          # Entry point
├── scheduler-daemon.sh      # procd scheduler
├── defaults.conf
├── player.html / admin.html
├── vendor/hls.min.js
└── lib/
    ├── core.sh              # Конфиг, пути, валидация
    ├── logger.sh
    ├── playlist.sh
    ├── epg.sh
    ├── server.sh            # start/stop через init.d
    ├── scheduler.sh
    ├── security.sh
    ├── cgi.sh               # Генерация admin.cgi + playlist/epg proxy
    ├── telegram.sh
    └── catchup.sh
```

Тесты: `tests/` в корне репозитория (shunit2).

### API Endpoints (`admin.cgi`)

| Endpoint | Auth | Описание |
|----------|------|----------|
| `?action=health` | Нет | server, playlist, epg, uptime, version |
| `?action=playlist_meta` | Нет | URLs + cache flags для плеера |
| `?action=playlist_proxy` / CGI `playlist_proxy.cgi` | Нет | stream M3U (no flash) |
| `?action=check_channel` | Токен* | Проверка канала |
| `?action=refresh_playlist` | Токен* | Обновить плейлист |
| `?action=refresh_epg` | Токен* | Обновить EPG |
| `?action=system_info` | Токен* | RAM, disk, uptime |
| `?action=server_status` | Токен* | Статус |
| `?action=server_start` / `server_stop` | Защита** | Через procd |
| `?action=get_catchup_url` | Токен* | Архивная ссылка |
| `?action=backup` / `import` / `factory_reset` | Защита** | Бэкап / сброс |

\* Если `API_TOKEN` задан — нужен заголовок `X-API-Token` (или Basic).  
\*\* Если задан пароль или токен — обязательны для mutating-действий.

## Установка

### Быстрая установка

```sh
wget -q -O - https://raw.githubusercontent.com/whatuneeed/IPTV-Manager/main/install.sh | sh
```

Неинтерактивно:

```sh
wget -q -O /tmp/install.sh https://raw.githubusercontent.com/whatuneeed/IPTV-Manager/main/install.sh
sh /tmp/install.sh --non-interactive
# или: --non-interactive --update / --uninstall
```

После установки: **Services → IPTV Manager** в LuCI, или `iptv` в SSH.

### Через .ipk

```sh
opkg install luci-app-iptv-manager_3.30.3-*.ipk
```

## Веб-интерфейс

| Страница | URL |
|----------|-----|
| Админ-панель | `http://192.168.1.1:8082/cgi-bin/admin.cgi` |
| Плейлист | `http://192.168.1.1:8082/playlist.m3u` |
| EPG | `http://192.168.1.1:8082/epg.xml` (symlink → `epg.cgi`) |
| HLS-плеер | `http://192.168.1.1:8082/player.html` |
| Proxy M3U (браузер) | `http://192.168.1.1:8082/cgi-bin/playlist_proxy.cgi` |

## Подключение телевизора

- **Плейлист:** `http://192.168.1.1:8082/playlist.m3u`
- **EPG:** `http://192.168.1.1:8082/epg.xml`

## CI/CD

| Проверка | Описание |
|----------|----------|
| Shellcheck | POSIX shell, падает при ошибках |
| Unit Tests | shunit2 (core, playlist, catchup, security, telegram) |
| Structure | модули, player/admin/hls, единая версия |

## Устранение неполадок

| Проблема | Решение |
|----------|---------|
| Сервер не стартует | `/etc/init.d/iptv-manager restart`; порт: `netstat -ln \| grep 8082` |
| LuCI Server не работает | `cp /www/luci-static/resources/view/iptv-manager/srv.cgi /www/cgi-bin/srv.cgi && chmod +x /www/cgi-bin/srv.cgi` |
| Админка «admin.html not found» | `sh /usr/share/iptv-manager/IPTV-Manager.sh --server` |
| LuCI не видит плагин | `/etc/init.d/rpcd restart` |

## FAQ

**Сброс настроек:** админка → Сброс, или удалите `/etc/iptv/*` (кроме необходимости) и перезапустите сервис.

**Полное удаление:** Настройки → «Удалить с роутера», или `sh install.sh --non-interactive --uninstall`, или `iptv` → Удалить.

## История

### v3.31
- Админка: «Удалить с роутера»; purge модули, /etc/iptv, LuCI, /tmp/iptv-*, luci cache
- CLI: `iptv_purge_all` в install.sh

### v3.30.3
- Theme: no toggle; auto from LuCI via `?theme=` (stronger dark detect)

### v3.30.2
- Fix embed: sync theme with LuCI (`?theme=dark|light`)

### v3.30.1
- Fix embed: светлый canvas под LuCI, табы+панель одним блоком, без белой дыры
- Скрыты лишние LuCI Save / Apply / Reset

### v3.30
- UI: underline tabs, один primary, secondary outline, без pill-чипов и зелёных кнопок
- Короче тексты; бэкап/сброс как ссылки; LuCI chrome без рамки

### v3.29
- Один source `admin.html` (share → copy в LuCI/install)
- Темы только light/dark (openwrt → dark)
- Удалены legacy LuCI views: `iptv.js` / `player.js` / `server.js`

### v3.28.1
- Fix: админка перезагружается после обновления (`ok` до restart uhttpd; poll `ontimeout`)

### v3.28
- `playlist_proxy.cgi` / `epg_proxy.cgi`: stream без записи на flash (link-mode плеер без CORS)
- Обзор: «Скачать настройки» / «Восстановить»; README self-help
- Telegram: только up/down, ошибка апдейта, link URL down
- TV keys: ←/→ канал, M mute, F fullscreen; install hard-fail без app.js/playlist.cgi/proxy/menu

### v3.27
- Design polish: без submenu IPTV/Плеер/Сервер; chrome в одну строку
- Admin/player embed-mode внутри LuCI; тёмный video stage; quieter channel list
- [Release](https://github.com/whatuneeed/IPTV-Manager/releases/tag/v3.27)

### v3.26
- Одна вкладка LuCI «IPTV Manager»: шапка (статус/старт-стоп) + Админка | Плеер
- Общий визуальный язык admin/player; плеер в link mode загружает M3U/EPG в браузере (`playlist_meta`)
- Старые пути `/iptv`, `/player`, `/server` ведут на единый экран

### v3.25
- EPG link mode: `EPG_CACHE=0`, `/epg.xml` → HTTP 302, без `/tmp/iptv-epg.xml.gz`
- Scheduler не качает EPG в link mode; таблица «сейчас в эфире» только при локальном кеше

### v3.24
- Режим «Не скачивать на роутер»: `PLAYLIST_CACHE=0`, `/playlist.m3u` → HTTP 302
- `playlist.cgi` + symlink; scheduler только проверяет URL в link mode

### v3.23
- UX-pass админки: status strip, onboarding, вкладка «Обзор»
- Точечный refresh вместо полного reload (кроме update/reset)
- Настройки сгруппированы; улучшена мобильная вёрстка

### v3.22 / 3.22.2
- Единый путь `/usr/share/iptv-manager`, procd, generate-assets.sh
- Security/CGI/catchup; vendor hls.js; install `--non-interactive`

### V3.21
- Модульная архитектура, CI

### V3 / V2 / V1
- Плеер, LuCI, админка, базовый HTTP

## Лицензия

MIT
