#!/bin/sh
# ==========================================
# IPTV Manager для OpenWrt v3.21 — Entry Point
# Загружает модули из lib/ и передаёт управление
# ==========================================

# Определяем базовую директорию
IPTV_MANAGER_DIR="$(cd "$(dirname "$0")" && pwd)"
IPTV_MANAGER_HOME="$IPTV_MANAGER_DIR"
export IPTV_MANAGER_HOME

# Загружаем модули
for _mod in "$IPTV_MANAGER_DIR/lib/core.sh" \
            "$IPTV_MANAGER_DIR/lib/logger.sh" \
            "$IPTV_MANAGER_DIR/lib/playlist.sh" \
            "$IPTV_MANAGER_DIR/lib/epg.sh" \
            "$IPTV_MANAGER_DIR/lib/server.sh" \
            "$IPTV_MANAGER_DIR/lib/scheduler.sh" \
            "$IPTV_MANAGER_DIR/lib/security.sh" \
            "$IPTV_MANAGER_DIR/lib/cgi.sh" \
            "$IPTV_MANAGER_DIR/lib/telegram.sh" \
            "$IPTV_MANAGER_DIR/lib/catchup.sh"; do
    if [ -f "$_mod" ]; then
        . "$_mod"
    else
        echo "ERROR: Module not found: $_mod" >&2
        exit 1
    fi
done
unset _mod

# NOTE: never sed -i this script while it is running — BusyBox ash then
# hits EOF and skips the rest (including --server CGI generation).

# Auto-update on startup (full tree via install.sh)
_auto_update() {
    local latest
    latest=$(fetch_remote_version 2>/dev/null)
    if [ -n "$latest" ] && [ "$latest" != "$IPTV_MANAGER_VERSION" ]; then
        echo -e "${CYAN}Доступна версия v$latest (у вас v$IPTV_MANAGER_VERSION). Обновляю...${NC}"
        log_info "Auto-update: v$IPTV_MANAGER_VERSION -> v$latest"
        telegram_update_available "$IPTV_MANAGER_VERSION" "$latest" 2>/dev/null || true
        local tmp="/tmp/iptv-install.sh"
        if wget -q --timeout=30 --no-check-certificate -O "$tmp" "$RAW_URL/install.sh" 2>/dev/null && [ -s "$tmp" ]; then
            sh "$tmp" --non-interactive --update
            rm -f "$tmp"
            log_info "Auto-update complete"
            exec sh "$IPTV_MANAGER_HOME/IPTV-Manager.sh"
        else
            log_error "Auto-update failed: could not download installer"
        fi
    fi
}
# Skip auto-update when generating assets for init/procd
case "$1" in --server|start|stop|status|restart) ;; *) _auto_update ;; esac

# Инициализация
core_init

# ==========================================
# Генерация server.html
# ==========================================
generate_server_html() {
    mkdir -p /www/iptv
    cat > /www/iptv/server.html << 'SERVEREOF'
<!DOCTYPE html>
<html lang="ru">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width,initial-scale=1.0">
<title>IPTV Manager — Сервер</title>
<style>
:root{--bg:#f0f2f5;--card:#fff;--text:#1a1a2e;--text2:#666;--border:#e0e0e0;--primary:#1a73e8;--success:#1e8e3e;--danger:#d93025;--btn-bg:#fafafa}
[data-theme="dark"]{--bg:#0a0e1a;--card:#1e293b;--text:#e2e8f0;--text2:#94a3b8;--border:#334155;--primary:#3b82f6;--success:#22c55e;--danger:#ef4444;--btn-bg:#0f172a}
*{margin:0;padding:0;box-sizing:border-box}
body{font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',sans-serif;background:var(--bg);color:var(--text);min-height:100vh;display:flex;align-items:center;justify-content:center;padding:10px}
.c{background:var(--card);border-radius:12px;padding:32px;border:1px solid var(--border);box-shadow:0 1px 3px rgba(0,0,0,.06);text-align:center;max-width:360px;width:90%}
h1{font-size:20px;margin-bottom:8px;color:var(--primary)}
#status{font-size:14px;color:var(--text2);margin:16px 0;padding:12px;background:var(--btn-bg);border-radius:8px;border:1px solid var(--border)}
.btns{display:flex;gap:10px;justify-content:center;margin-top:20px}
.b{padding:10px 24px;border:none;border-radius:8px;font-size:14px;font-weight:600;cursor:pointer;color:#fff}
.bs{background:var(--success)}.bs:hover{background:#137333}
.bd{background:var(--danger)}.bd:hover{background:#b3261e}
.b:disabled{opacity:.5;cursor:default}
.p{font-size:11px;color:var(--text2);margin-top:16px}
</style>
</head>
<body>
<div class="c">
<h1>Сервер</h1>
<div id="status">Загрузка...</div>
<div class="btns">
<button class="b bs" id="startBtn">Запустить</button>
<button class="b bd" id="stopBtn">Остановить</button>
</div>
<p class="p">Управление IPTV сервером</p>
</div>
<script>
var API='/cgi-bin/srv.cgi';
if(window.parent!==window){document.documentElement.setAttribute('data-theme','dark')}
else{try{var t=localStorage.getItem('iptv-theme');if(t==='dark'||t==='openwrt')document.documentElement.setAttribute('data-theme','dark')}catch(e){}}
function qs(s){return document.querySelector(s)}
function setStatus(working){
qs('#status').textContent=working?'● Запущен':'○ Остановлен';
qs('#status').style.color=working?'var(--success)':'var(--text2)';
var sb=qs('#startBtn');sb.disabled=false;sb.textContent=working?'\u2713 Работает':'Запустить';
var ob=qs('#stopBtn');ob.disabled=!working;
}
function chk(){var x=new XMLHttpRequest();x.open('GET',API+'?action=server_status',true);x.timeout=5000;x.onload=function(){try{var r=JSON.parse(x.responseText);setStatus(r.status==='ok'&&r.output.indexOf('running')>-1)}catch(e){setStatus(false)}};x.onerror=x.ontimeout=function(){setStatus(false)};x.send()}
qs('#startBtn').onclick=function(){this.disabled=true;this.textContent='Запуск...';qs('#status').textContent='Запуск...';qs('#status').style.color='var(--primary)';var x=new XMLHttpRequest();x.open('GET',API+'?action=server_start',true);x.timeout=15000;x.onload=function(){setTimeout(chk,10000)};x.onerror=x.ontimeout=function(){setTimeout(chk,10000)};x.send()};
qs('#stopBtn').onclick=function(){this.disabled=true;this.textContent='Остановка...';qs('#status').textContent='Остановка...';qs('#status').style.color='var(--danger)';var x=new XMLHttpRequest();x.open('GET',API+'?action=server_stop',true);x.timeout=15000;x.onload=function(){setTimeout(chk,5000)};x.onerror=x.ontimeout=function(){setTimeout(chk,5000)};x.send()};
chk();
</script>
</body>
</html>
SERVEREOF
}

# ==========================================
# Генерация srv.cgi для LuCI
# ==========================================
generate_srv_cgi() {
    mkdir -p /www/cgi-bin || { log_error "Failed to create /www/cgi-bin"; return 1; }
    # Prefer packaged srv.cgi (auth + procd)
    if [ -f /www/luci-static/resources/view/iptv-manager/srv.cgi ]; then
        cp /www/luci-static/resources/view/iptv-manager/srv.cgi /www/cgi-bin/srv.cgi
        chmod 755 /www/cgi-bin/srv.cgi
    elif [ -f "$IPTV_MANAGER_HOME/../luci-static/resources/view/iptv-manager/srv.cgi" ]; then
        cp "$IPTV_MANAGER_HOME/../luci-static/resources/view/iptv-manager/srv.cgi" /www/cgi-bin/srv.cgi
        chmod 755 /www/cgi-bin/srv.cgi
    else
        cat > /www/cgi-bin/srv.cgi << 'SRVEOF'
#!/bin/sh
# Fallback — prefer packaged htdocs/srv.cgi
SEC=/etc/iptv/security.conf
JSON() { printf 'Content-Type: application/json\r\n\r\n'; }
HDR() { printf 'Content-Type: text/html; charset=utf-8\r\n\r\n'; }
auth_ok() {
    [ -f "$SEC" ] || return 0
    . "$SEC" 2>/dev/null
    [ -z "$API_TOKEN" ] && [ -z "$ADMIN_USER" ] && return 0
    [ -n "$API_TOKEN" ] && [ "${HTTP_X_API_TOKEN:-}" = "$API_TOKEN" ] && return 0
    [ -n "$ADMIN_USER" ] && [ -n "${HTTP_AUTHORIZATION:-}" ] && return 0
    return 1
}
ACT=$(echo "$QUERY_STRING" | sed -n 's/.*action=\([^&]*\).*/\1/p')
case "$ACT" in
    start|stop)
        JSON
        auth_ok || { printf '{"ok":false,"error":"unauthorized"}'; exit 0; }
        if [ "$ACT" = "start" ]; then
            /etc/init.d/iptv-manager restart >/dev/null 2>&1 &
        else
            /etc/init.d/iptv-manager stop >/dev/null 2>&1 &
        fi
        printf '{"ok":true}'
        ;;
    status)
        JSON
        if /etc/init.d/iptv-manager status 2>/dev/null | grep -q running; then
            printf '{"ok":true,"running":true}'
        else
            printf '{"ok":true,"running":false}'
        fi
        ;;
    *)
        HDR
        [ -f /www/luci-static/resources/view/iptv-manager/srv.html ] && cat /www/luci-static/resources/view/iptv-manager/srv.html || echo "<h3>srv.html missing</h3>"
        ;;
esac
SRVEOF
        chmod 755 /www/cgi-bin/srv.cgi
    fi
    if [ -f /www/luci-static/resources/view/iptv-manager/srv.html ]; then
        cp /www/luci-static/resources/view/iptv-manager/srv.html /www/cgi-bin/srv.html || true
    fi
}

# ==========================================
# Генерация CGI — использует модуль cgi.sh
# ==========================================
generate_cgi() {
    cgi_generate_admin
    cgi_generate_epg
    cgi_generate_playlist
    if [ -f /www/iptv/cgi-bin/playlist.cgi ]; then
        cp /www/iptv/cgi-bin/playlist.cgi /www/iptv/playlist.m3u
        chmod 755 /www/iptv/playlist.m3u
    fi
}

generate_player() {
    mkdir -p /www/iptv/vendor
    if [ -f "$IPTV_MANAGER_HOME/player.html" ]; then
        cp "$IPTV_MANAGER_HOME/player.html" /www/iptv/player.html 2>/dev/null || true
    elif [ -f /etc/iptv/player.html ]; then
        cp /etc/iptv/player.html /www/iptv/player.html 2>/dev/null || true
    fi
    if [ -f "$IPTV_MANAGER_HOME/admin.html" ]; then
        cp "$IPTV_MANAGER_HOME/admin.html" /www/iptv/admin.html 2>/dev/null || true
    elif [ -f /www/luci-static/resources/view/iptv-manager/admin.html ]; then
        cp /www/luci-static/resources/view/iptv-manager/admin.html /www/iptv/admin.html 2>/dev/null || true
    fi
    if [ -f "$IPTV_MANAGER_HOME/vendor/hls.min.js" ]; then
        cp "$IPTV_MANAGER_HOME/vendor/hls.min.js" /www/iptv/vendor/hls.min.js 2>/dev/null || true
    fi
}

# ==========================================
# Главное меню (SSH)
# ==========================================
print_header() {
    clear
    load_sched
    [ -z "$PLAYLIST_INTERVAL" ] && PLAYLIST_INTERVAL="0"
    [ -z "$EPG_INTERVAL" ] && EPG_INTERVAL="0"
    [ -z "$PLAYLIST_LAST_UPDATE" ] && PLAYLIST_LAST_UPDATE="—"
    [ -z "$EPG_LAST_UPDATE" ] && EPG_LAST_UPDATE="--"

    local ch; ch=$(get_ch)
    local srv_status="❌ Остановлен"
    local srv_uptime="—"

    if [ -f "$HTTPD_PID" ] && kill -0 "$(cat "$HTTPD_PID" 2>/dev/null)" 2>/dev/null; then
        srv_status="✅ Запущен"
        if [ -f "$STARTUP_TIME" ]; then
            local _sn; _sn=$(cat "$STARTUP_TIME" 2>/dev/null)
            if [ -n "$_sn" ]; then
                local _now; _now=$(date +%s)
                local _diff=$((_now - _sn))
                if [ "$_diff" -gt 0 ] 2>/dev/null; then
                    local _id=$((_diff / 86400)); local _ih=$(((_diff % 86400) / 3600)); local _im=$(((_diff % 3600) / 60))
                    srv_uptime=""; [ "$_id" -gt 0 ] && srv_uptime="${_id}д "
                    srv_uptime="${srv_uptime}${_ih}ч ${_im}м"
                fi
            fi
        fi
    fi

    load_config; load_epg
    local display_epg="❌"; [ -n "$EPG_URL" ] && display_epg="✅"
    local display_ram="0K"; [ -d /etc/iptv ] && display_ram=$(du -sh /etc/iptv 2>/dev/null | cut -f1)
    local display_disk="0K"; [ -d /www/iptv ] && display_disk=$(du -sh /www/iptv 2>/dev/null | cut -f1)

    local hd_count=0; [ -f "$PLAYLIST_FILE" ] && hd_count=$(grep -ci "hd\|1080\|4k\|2160\|uhd" "$PLAYLIST_FILE" 2>/dev/null || true)
    [ -z "$hd_count" ] && hd_count=0
    local sd_count=$((ch - hd_count)); [ "$sd_count" -lt 0 ] 2>/dev/null && sd_count=0
    local groups=""; [ -f "$PLAYLIST_FILE" ] && groups=$(grep -o 'group-title="[^"]*"' "$PLAYLIST_FILE" 2>/dev/null | sed 's/group-title="//;s/"//' | sort -u | grep . || true)
    local grp_count=0; [ -n "$groups" ] && grp_count=$(echo "$groups" | wc -l | tr -d ' ')

    echo ""
    echo -e "══════════════════════════════════════════"
    echo -e "     IPTV Manager v${CYAN}$IPTV_MANAGER_VERSION${NC}                   "
    echo -e "══════════════════════════════════════════"
    echo -e "🌐 ${CYAN}$LAN_IP${NC}:${CYAN}$IPTV_PORT${NC}"
    echo -e "📺 ${GREEN}${ch}${NC} каналов 🎬 HD:${CYAN}${hd_count}${NC}  SD:${CYAN}${sd_count}${NC} 📂 ${CYAN}${grp_count}${NC} групп"
    echo -e "📡 EPG: ${CYAN}${display_epg}${NC}  💾 ${CYAN}${display_ram}${NC}  🗄 ${CYAN}${display_disk}${NC}"
    echo -e "🖥 Сервер: ${GREEN}${srv_status}${NC}  ⏱ ${CYAN}${srv_uptime}${NC}"
    echo -e "══════════════════════════════════════════"
}

show_menu() {
    print_header
    load_config
    echo -e "${YELLOW}── 💡 Главное меню ────────────────────────${NC}"
    echo -e "  📌 ${CYAN}Админка:${NC}  http://$LAN_IP:$IPTV_PORT/cgi-bin/admin.cgi"
    echo -e "  📌 ${CYAN}Плейлист:${NC} http://$LAN_IP:$IPTV_PORT/playlist.m3u"
    echo -e "  📌 ${CYAN}EPG:${NC}      http://$LAN_IP:$IPTV_PORT/epg.xml  (cgi)"
    echo ""
    echo -e "  ${CYAN}1)${NC} ${GREEN}📡  Плейлист${NC}"
    echo -e "  ${CYAN}2)${NC} ${GREEN}📺  Телепрограмма${NC}"
    echo -e "  ${CYAN}3)${NC} ${GREEN}🔧  Сервер${NC}"
    echo -e "  ${CYAN}4)${NC} ${GREEN}⏰  Расписание${NC}"
    echo -e "  ${CYAN}5)${NC} ${GREEN}🔒  Безопасность${NC}"
    echo -e "  ${CYAN}6)${NC} ${GREEN}💾  Бэкап${NC}"
    echo -e "  ${CYAN}7)${NC} ${GREEN}🔄  Обновление${NC}"
    echo -e "  ${CYAN}8)${NC} ${GREEN}📱  Telegram${NC}"
    echo -e "  ${CYAN}9)${NC} ${GREEN}🗑️   Удалить${NC}"
    echo ""
    echo -e "${CYAN} 0) Выход${NC}"
    echo ""
    echo -ne "${YELLOW}> ${NC}"
    read c </dev/tty
    case "$c" in
        1) menu_playlist ;; 2) menu_epg ;; 3) menu_server ;;
        4) menu_schedule ;; 5) menu_security ;; 6) menu_backup ;;
        7) menu_update ;; 8) telegram_setup ;; 9) menu_uninstall ;; 0) exit 0 ;; *) echo_info "Отмена" ;;
    esac
    PAUSE
}

# Упрощённые меню-функции (полные — в оригинальном скрипте)
menu_playlist() {
    print_header; load_config
    echo -e "${YELLOW}── 📡 Плейлист ──────────────────────────${NC}"
    echo -e "  Каналов: ${GREEN}$(get_ch)${NC}"
    echo ""
    echo -e "${CYAN} 1) Загрузить по ссылке${NC}"
    echo -e "${CYAN} 2) Обновить${NC}"
    echo -e "${CYAN} 3) Удалить${NC}"
    echo -e "${CYAN} 9) Назад${NC}"
    echo ""
    echo -ne "${YELLOW}> ${NC}"; read c </dev/tty
    case "$c" in
        1) echo -ne "${YELLOW}URL: ${NC}"; read url </dev/tty
           if [ -n "$url" ]; then
               # Default: link mode (302) — no M3U on flash
               save_config "url" "$url" "" "0"
               echo "#EXTM3U" > "$PLAYLIST_FILE"
               rm -f /www/iptv/channels.json
               echo_success "Ссылка сохранена (редирект /playlist.m3u)"
               server_start
           fi ;;
        2) playlist_refresh && server_start ;;
        3) playlist_remove; server_stop ;;
    esac
}

menu_epg() {
    print_header; load_epg
    echo -e "${YELLOW}── 📺 EPG ─────────────────────────${NC}"
    echo -e "  URL: ${CYAN}${EPG_URL:--}${NC}"
    echo ""
    echo -e "${CYAN} 1) Настроить${NC}"
    echo -e "${CYAN} 2) Обновить${NC}"
    echo -e "${CYAN} 3) Удалить${NC}"
    echo -e "${CYAN} 9) Назад${NC}"
    echo ""
    echo -ne "${YELLOW}> ${NC}"; read c </dev/tty
    case "$c" in
        1) echo -ne "${YELLOW}EPG URL: ${NC}"; read url </dev/tty
           if [ -n "$url" ]; then
               epg_download "$url" "0"
               echo_success "Ссылка EPG сохранена (редирект)"
           fi ;;
        2) epg_refresh ;;
        3) epg_remove ;;
    esac
}

menu_server() {
    print_header
    echo -e "${YELLOW}── 🔧 Сервер ────────────────────────${NC}"
    echo -e "  Статус: ${CYAN}$(server_status)${NC}"
    echo ""
    echo -e "${CYAN} 1) Запустить/Остановить${NC}"
    echo -e "${CYAN} 2) Перезапустить${NC}"
    echo -e "${CYAN} 9) Назад${NC}"
    echo ""
    echo -ne "${YELLOW}> ${NC}"; read c </dev/tty
    case "$c" in
        1) if [ "$(server_status)" = "running" ]; then server_stop; else server_start; fi ;;
        2) server_stop; sleep 1; server_start ;;
    esac
}

menu_schedule() {
    print_header; load_sched
    local pl_iv="$PLAYLIST_INTERVAL" ep_iv="$EPG_INTERVAL" pl_lu="$PLAYLIST_LAST_UPDATE" ep_lu="$EPG_LAST_UPDATE"
    echo -e "${YELLOW}── ⏰ Расписание ───────────────────────${NC}"
    echo -e "  Плейлист: ${CYAN}$(int_text $pl_iv)${NC}  EPG: ${CYAN}$(int_text $ep_iv)${NC}"
    echo ""
    echo -e "${CYAN}── Плейлист ──${NC}"
    echo -e "${CYAN} 1) Каждый час${NC}"
    echo -e "${CYAN} 2) Каждые 6ч${NC}"
    echo -e "${CYAN} 3) Каждые 12ч${NC}"
    echo -e "${CYAN} 4) Раз в сутки${NC}"
    echo -e "${CYAN} 5) Выкл${NC}"
    echo -e "${CYAN}── EPG ──${NC}"
    echo -e "${CYAN} 6) Каждый час${NC}"
    echo -e "${CYAN} 7) Каждые 6ч${NC}"
    echo -e "${CYAN} 8) Выкл EPG${NC}"
    echo -e "${CYAN} 9) Назад${NC}"
    echo ""
    echo -ne "${YELLOW}> ${NC}"; read c </dev/tty
    case "$c" in
        1) pl_iv=1;; 2) pl_iv=6;; 3) pl_iv=12;; 4) pl_iv=24;; 5) pl_iv=0;;
        6) ep_iv=1;; 7) ep_iv=6;; 8) ep_iv=0;;
        9) return ;;
        *) return ;;
    esac
    save_sched "$pl_iv" "$ep_iv" "$pl_lu" "$ep_lu"
    scheduler_start
    echo_success "Сохранено: плейлист $(int_text $pl_iv), EPG $(int_text $ep_iv)"
}

menu_security() {
    print_header; . "$SECURITY_FILE" 2>/dev/null
    echo -e "${YELLOW}── 🔒 Безопасность ──────────────────────${NC}"
    echo -e "  Пароль: ${CYAN}${ADMIN_USER:--}${NC}"
    echo -e "  API токен: ${CYAN}${API_TOKEN:+установлен}${API_TOKEN:--}${NC}"
    echo -e "  Whitelist: ${CYAN}$(wc -l < "$WHITELIST_FILE" 2>/dev/null | tr -d ' ')${NC} IP"
    echo ""
    echo -e "${CYAN} 1) Пароль${NC}"
    echo -e "${CYAN} 2) API токен${NC}"
    echo -e "${CYAN} 3) IP whitelist (через пробел)${NC}"
    echo -e "${CYAN} 9) Назад${NC}"
    echo ""
    echo -ne "${YELLOW}> ${NC}"; read c </dev/tty
    case "$c" in
        1) echo -ne "${YELLOW}Логин: ${NC}"; read u </dev/tty
           echo -ne "${YELLOW}Пароль: ${NC}"; stty -echo; read p </dev/tty; stty echo; echo ""
           security_set_password "$u" "$p" ;;
        2) echo -ne "${YELLOW}Токен: ${NC}"; read t </dev/tty
           security_set_token "$t" ;;
        3) echo -ne "${YELLOW}IP: ${NC}"; read ips </dev/tty
           security_set_whitelist "$ips" ;;
    esac
}

menu_backup() {
    print_header
    echo -e "${YELLOW}── 💾 Бэкап ────────────────────────${NC}"
    echo -e "${CYAN} 1) Создать${NC}"
    echo -e "${CYAN} 2) Восстановить${NC}"
    echo -e "${CYAN} 9) Назад${NC}"
    echo ""
    echo -ne "${YELLOW}> ${NC}"; read c </dev/tty
    case "$c" in
        1) BF="/tmp/iptv-backup-$(date +%Y%m%d%H%M%S).tar.gz"
           tar czf "$BF" -C /etc iptv 2>/dev/null && echo_success "Бэкап: $BF" ;;
        2) echo -ne "${YELLOW}Путь к архиву: ${NC}"; read f </dev/tty
           if [ -f "$f" ]; then
               mkdir -p /tmp/iptv-restore-$$
               if tar xzf "$f" -C /tmp/iptv-restore-$$ 2>/dev/null && [ -d /tmp/iptv-restore-$$/iptv ]; then
                   for _bf in iptv.conf epg.conf schedule.conf security.conf favorites.json provider.conf playlist.m3u telegram.conf ip_whitelist.txt; do
                       [ -f "/tmp/iptv-restore-$$/iptv/$_bf" ] && cp "/tmp/iptv-restore-$$/iptv/$_bf" "$IPTV_DIR/"
                   done
                   chmod 600 "$SECURITY_FILE" "$IPTV_DIR/telegram.conf" 2>/dev/null || true
                   echo_success "Восстановлено"
               else
                   echo_error "Ошибка архива"
               fi
               rm -rf /tmp/iptv-restore-$$
           fi ;;
    esac
}

menu_update() {
    print_header
    echo -e "${YELLOW}── 🔄 Обновление ────────────────────────${NC}"
    echo -e "  Версия: ${CYAN}$IPTV_MANAGER_VERSION${NC}"
    echo ""
    local latest
    latest=$(fetch_remote_version 2>/dev/null)
    echo -e "  Доступна: ${CYAN}${latest:--}${NC}"
    echo ""
    echo -e "${CYAN} 1) Обновить${NC}"
    echo -e "${CYAN} 2) Сброс к заводским${NC}"
    echo -e "${CYAN} 9) Назад${NC}"
    echo ""
    echo -ne "${YELLOW}> ${NC}"; read c </dev/tty
    case "$c" in
        1) _auto_update ;;
        2) echo -ne "${YELLOW}Сбросить? (y/N): ${NC}"; read ans </dev/tty
           case "$ans" in y|Y)
               server_stop
               rm -f "$IPTV_DIR/iptv.conf" "$IPTV_DIR/epg.conf" "$IPTV_DIR/schedule.conf" \
                     "$IPTV_DIR/security.conf" "$IPTV_DIR/favorites.json" "$IPTV_DIR/provider.conf" \
                     "$IPTV_DIR/playlist.m3u" "$IPTV_DIR/telegram.conf"
               exec sh "$IPTV_MANAGER_HOME/IPTV-Manager.sh"
               ;;
           esac ;;
    esac
}

menu_uninstall() {
    print_header
    echo -e "${YELLOW}── ❌ Полное удаление ───────────────────${NC}"
    echo -e "  Будет удалено:"
    echo -e "  • /usr/share/iptv-manager/"
    echo -e "  • /etc/iptv/ (+ uci iptv)"
    echo -e "  • /www/iptv/ + LuCI views/menu/ACL"
    echo -e "  • init, symlink, /tmp/iptv-*, luci cache"
    echo ""
    echo -ne "${YELLOW}Удалить IPTV Manager полностью? (y/N): ${NC}"; read ans </dev/tty
    case "$ans" in
        y|Y)
            echo_info "Останавливаем и чистим..."
            server_stop 2>/dev/null
            scheduler_stop 2>/dev/null
            remove_watchdog 2>/dev/null
            if [ -f /tmp/iptv-install.sh ] || wget -q --timeout=20 --no-check-certificate -O /tmp/iptv-install.sh \
                "https://raw.githubusercontent.com/${GITHUB_REPO:-whatuneeed/IPTV-Manager}/${GITHUB_BRANCH:-main}/install.sh" 2>/dev/null; then
                # Prefer shared purge from installer when available
                if grep -q 'iptv_purge_all' /tmp/iptv-install.sh 2>/dev/null; then
                    sh -c '. /tmp/iptv-install.sh; iptv_purge_all' 2>/dev/null || true
                fi
            fi
            # Always run local thorough cleanup (idempotent)
            /etc/init.d/iptv-manager stop 2>/dev/null || true
            kill "$(pgrep -f 'uhttpd.*8082')" 2>/dev/null || true
            rm -rf /usr/share/iptv-manager /etc/iptv /www/iptv \
                   /www/luci-static/resources/view/iptv-manager
            rm -f /usr/share/luci/menu.d/luci-app-iptv-manager.json \
                  /usr/share/rpcd/acl.d/luci-app-iptv-manager.json \
                  /www/cgi-bin/srv.cgi /www/cgi-bin/srv.html \
                  /etc/init.d/iptv-manager /etc/uci-defaults/99-luci-iptv-manager \
                  /etc/config/iptv_uhttpd /etc/config/iptv \
                  /usr/bin/iptv-watchdog.sh /usr/bin/iptv \
                  /var/run/iptv-httpd.pid /var/run/iptv-scheduler.pid
            sed -i '/iptv-watchdog/d;/iptv-manager/d;/iptv-scheduler/d' /etc/rc.local 2>/dev/null || true
            rm -rf /tmp/iptv-restore-* 2>/dev/null || true
            rm -f /tmp/iptv-* /tmp/epg-dl.tmp /tmp/rf_tmp /tmp/iptv-epg.xml /tmp/iptv-epg.xml.gz /tmp/iptv-blocked-* 2>/dev/null || true
            rm -rf /tmp/luci-modulecache /tmp/luci-indexcache* /tmp/luci-*cache* 2>/dev/null || true
            uci -q delete iptv 2>/dev/null || true
            uci -q commit iptv 2>/dev/null || true
            /etc/init.d/rpcd restart 2>/dev/null || true
            echo_success "IPTV Manager полностью удалён"
            echo_info "Для выхода введите Enter"
            ;;
        *) echo_info "Отмена"; return ;;
    esac
}

# ==========================================
# Express setup (первый запуск)
# ==========================================
express_setup() {
    echo_color "Экспресс-настройка IPTV Manager"
    echo ""
    local default_pl="https://raw.githubusercontent.com/smolnp/IPTVru/refs/heads/gh-pages/IPTVru.m3u"
    echo -e "${YELLOW}[1/5] URL плейлиста${NC}"
    echo -e "  Enter = $default_pl"
    echo -ne "${YELLOW}URL: ${NC}"; read pl_url </dev/tty
    [ -z "$pl_url" ] && pl_url="$default_pl"
    save_config "url" "$pl_url" "" "0"
    _cfg_write_kv "$CONFIG_FILE" PLAYLIST_TYPE "url" PLAYLIST_URL "$pl_url" PLAYLIST_SOURCE "" PLAYLIST_NAME "TV" PLAYLIST_CACHE "0"
    echo "#EXTM3U" > "$PLAYLIST_FILE"
    rm -f /www/iptv/channels.json
    echo_success "Ссылка сохранена (редирект, без скачивания на роутер)"

    echo -e "${YELLOW}[2/5] EPG URL (Enter = пропустить)${NC}"
    echo -ne "${YELLOW}EPG: ${NC}"; read epg_url </dev/tty
    if [ -n "$epg_url" ]; then
        epg_download "$epg_url" "0" || echo_error "EPG не сохранён"
        echo_success "Ссылка EPG сохранена (редирект, без скачивания)"
    else
        echo_info "EPG пропущен"
    fi

    echo -e "${YELLOW}[3/5] Пароль админки (Enter = без пароля)${NC}"
    echo -ne "${YELLOW}Логин: ${NC}"; read su </dev/tty
    if [ -n "$su" ]; then
        echo -ne "${YELLOW}Пароль: ${NC}"; stty -echo; read sp </dev/tty; stty echo; echo ""
        security_set_password "$su" "$sp"
    fi

    echo -e "${YELLOW}[4/5] Расписание: каждые 6ч...${NC}"
    save_sched "6" "0" "$(get_ts)" "$(get_ts)"
    scheduler_start

    echo -e "${YELLOW}[5/5] Запускаю сервер...${NC}"
    server_start

    echo ""
    echo_color "Готово! http://$LAN_IP:$IPTV_PORT/cgi-bin/admin.cgi"
}

# ==========================================
# Проверка: нужна ли настройка?
# ==========================================
_needs_setup() {
    load_config
    local has_pl=false
    [ -n "$PLAYLIST_TYPE" ] && [ -n "$PLAYLIST_URL" ] && has_pl=true
    local srv_running=false
    [ -f "$HTTPD_PID" ] && kill -0 "$(cat "$HTTPD_PID" 2>/dev/null)" 2>/dev/null && srv_running=true
    if [ "$has_pl" = "false" ] && [ "$srv_running" = "false" ]; then
        return 0  # needs setup
    fi
    return 1
}

# ==========================================
# CLI: start/stop/status/restart/--server
# (после определения generate_* — иначе CGI не создаётся)
# ==========================================
case "$1" in
    start)
        echo "=== Запуск IPTV-сервера ==="
        server_start
        exit $?
        ;;
    stop)
        echo "=== Остановка IPTV-сервера ==="
        server_stop
        exit 0
        ;;
    status)
        server_status
        exit 0
        ;;
    restart)
        server_stop
        sleep 1
        server_start
        exit $?
        ;;
    --server)
        # Для procd init — только генерация CGI, без запуска сервера
        if [ -f "$IPTV_MANAGER_HOME/generate-assets.sh" ]; then
            sh "$IPTV_MANAGER_HOME/generate-assets.sh"
        else
            generate_cgi
            generate_player
            generate_srv_cgi
        fi
        exit $?
        ;;
esac

# ==========================================
# Главный цикл
# ==========================================
if _needs_setup; then
    echo ""
    echo -e "${YELLOW}💡 IPTV Manager не настроен. Нажмите 1 для быстрой настройки.${NC}"
    echo ""
    echo -e "${CYAN} 1) Запустить настройку${NC}"
    echo -e "${CYAN} 0) Выход${NC}"
    echo ""
    echo -ne "${YELLOW}> ${NC}"
    read c </dev/tty
    case "$c" in 1) express_setup;; *) exit 0;; esac
fi

while true; do show_menu; done
