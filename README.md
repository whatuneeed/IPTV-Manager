# IPTV Manager для OpenWrt

Лёгкий IPTV-стек **на роутере**: плейлист и EPG для ТВ/проектора, веб-админка и HLS-плеер в LuCI — без толстого кеша на флешке.

**Текущая версия: v3.32.1**

Подходит, если нужно:

- отдать плейлист на проектор / Smart TV (`http://РОУТЕР:8082/playlist.m3u`);
- держать на роутере только URL источника (link mode), а не гигабайты M3U/EPG;
- управлять всем из **Services → IPTV Manager** в LuCI.

Не претендует на TiviMate/облако/аккаунты — один роутер, один дом.

---

## Что умеет

| Область | Функции |
|--------|---------|
| **Плейлист** | Link mode (302 на источник) или локальный кеш; merge/проверка URL; `/playlist.m3u` |
| **EPG** | То же: link или кеш в `/tmp`; `/epg.xml` |
| **Плеер** | HLS в браузере/LuCI, список каналов, EPG overlay, catchup, PiP, fullscreen |
| **Прокси** | `playlist_proxy` / `epg_proxy` — браузер без CORS, на flash ничего не пишется |
| **LuCI** | Один пункт меню: Админка \| Плеер, старт/стоп сервера |
| **Обзор** | Health (сервер / плейлист / EPG / версия / апдейт), проверка источника, бэкап |
| **Безопасность** | Пароль (Basic), API-токен, IP whitelist, rate limit |
| **Авто** | Расписание обновлений (в link mode не качает), Telegram (up/down, ошибка апдейта, link down) |
| **Обслуживание** | Обновление с GitHub, бэкап/восстановление conf, полный uninstall с подчисткой |

### Link mode (по умолчанию)

Роутер хранит только URL в `/etc/iptv/*.conf`.  
Клиенты ходят на `http://РОУТЕР:8082/playlist.m3u` → **HTTP 302** на источник.  
Флешка не забивается; для браузера в LuCI — same-origin proxy.

---

## Быстрый старт

```sh
wget -q -O - https://raw.githubusercontent.com/whatuneeed/IPTV-Manager/main/install.sh | sh
```

Неинтерактивно:

```sh
wget -q -O /tmp/install.sh https://raw.githubusercontent.com/whatuneeed/IPTV-Manager/main/install.sh
sh /tmp/install.sh --non-interactive
# обновить:  --non-interactive --update
# удалить:   --non-interactive --uninstall
```

После установки:

1. LuCI → **Services → IPTV Manager**
2. Вставить URL M3U (и EPG по желанию), оставить «Не скачивать на роутер»
3. В проекторе: `http://IP-РОУТЕРА:8082/playlist.m3u` и `…/epg.xml`

CLI: команда `iptv` по SSH.

### Требования

- OpenWrt 21+  
- Порт **8082** (меняется в `defaults.conf`)  
- Пакеты: `uhttpd`, `gzip`, `wget-ssl`, `busybox`

---

## Интерфейс

| Где | Зачем |
|-----|--------|
| **Обзор** | Статус, проверка источника, обновить плейлист/EPG, бэкап, плеер |
| **Каналы** | Список (если не link-only), избранное, проверка |
| **Плейлист / EPG** | URL, режим ссылки/кеша, merge |
| **Настройки** | Расписание, пароль/токен, Telegram, обновление, сброс, **удалить с роутера** |
| **Плеер** | Просмотр; клавиши ←/→ канал, пробел, M mute, F fullscreen |

Тема в LuCI подстраивается под тему OpenWrt автоматически (без своего переключателя).

---

## URL для клиентов

Замените `192.168.1.1` на IP роутера:

| Назначение | URL |
|------------|-----|
| Плейлист (ТВ / проектор) | `http://192.168.1.1:8082/playlist.m3u` |
| EPG | `http://192.168.1.1:8082/epg.xml` |
| Админка | `http://192.168.1.1:8082/cgi-bin/admin.cgi` |
| Плеер | `http://192.168.1.1:8082/player.html` |
| Proxy M3U (браузер) | `http://192.168.1.1:8082/cgi-bin/playlist_proxy.cgi` |

---

## Безопасность (кратко)

- Без пароля/токена админка доступна в LAN — на Обзоре будет предупреждение.  
- Плейлист и плеер в LAN остаются открытыми (так задумано для ТВ).  
- Не пробрасывайте `:8082` в интернет без пароля и whitelist.

---

## Обслуживание

| Действие | Как |
|----------|-----|
| Обновить | Настройки → Обновить, или `install.sh --non-interactive --update` |
| Бэкап | Обзор → Скачать настройки (только `/etc/iptv`) |
| Удалить полностью | Настройки → Удалить с роутера, или `install.sh --non-interactive --uninstall` |
| Лог апдейта | `/tmp/iptv-update.log` |
| Лог uninstall | `/tmp/iptv-uninstall.log` |

### Smoke после обновления

1. LuCI → IPTV Manager открывается  
2. Обзор показывает сервер OK и версию  
3. В link mode `/playlist.m3u` → 302  
4. Плеер в LuCI и проектор играют  

---

## Архитектура

```
/usr/share/iptv-manager/     код (shell + HTML)
/etc/iptv/                   конфиги, избранное
/www/iptv/                   runtime CGI + player/admin
порт 8082                    uhttpd (procd)
```

Исходники: `luci-app-iptv-manager/` + `install.sh` + `tests/` (shunit2).

### Полезные API (`admin.cgi`)

| action | Auth | Назначение |
|--------|------|------------|
| `health` | нет | сервер, playlist/epg mode, version, auth, update_state |
| `check_link` | нет* | spider PLAYLIST_URL / EPG_URL в link mode |
| `playlist_meta` | нет | URL для плеера |
| `backup` / `import` / `full_uninstall` | защита** | бэкап / восстановление / wipe |

\* в LAN; \*\* если задан пароль или токен.

---

## Troubleshooting

| Симптом | Что сделать |
|---------|-------------|
| Сервер не отвечает | `/etc/init.d/iptv-manager restart`; `netstat -ln \| grep 8082` |
| LuCI пустой / нет app | Обновить пакет; `rm -rf /tmp/luci-*cache*` |
| Плеер без каналов (CORS) | Нужен proxy (есть с v3.28+); обновитесь |
| Fullscreen в LuCI | Нужен v3.31.1+ (postMessage) |
| Тема «ломается» | v3.30.3+ — тема от LuCI через `?theme=` |
| После uninstall остался пункт меню | `/etc/init.d/rpcd restart` |

---

## История (кратко)

### v3.32.1
- Единый player.html в install (без устаревшей корневой копии)
- URL плейлиста/EPG видны в LuCI embed; onboard до первого URL
- Плейлист: merge/сырой M3U свёрнуты в «Дополнительно»

### v3.32
- Обзор: health-панель, warn без auth, «Проверить источник»
- README: описание продукта для пользователей

### v3.31 / 3.31.1
- Полное удаление с роутера + purge
- Fix fullscreen в embed

### v3.30.x
- Спокойный UI, тема от LuCI, embed без белой дыры

### v3.28–v3.29
- playlist_proxy, бэкап на Обзоре, один admin.html, light/dark

### v3.24–v3.27
- Link mode playlist/EPG, единый LuCI, design polish

Полные notes — в [Releases](https://github.com/whatuneeed/IPTV-Manager/releases).

---

## Лицензия

MIT
