#!/bin/sh
# ==========================================
# IPTV Manager — Server module
# Lifecycle через /etc/init.d/iptv-manager (procd)
# ==========================================

_prepare_www() {
    mkdir -p "$WWW_DIR" "$CGI_DIR" /www/cgi-bin || { log_error "Failed to create directories"; return 1; }

    if [ -f "$IPTV_MANAGER_HOME/admin.html" ]; then
        cp "$IPTV_MANAGER_HOME/admin.html" "$WWW_DIR/admin.html" 2>/dev/null || true
    elif [ -f /www/luci-static/resources/view/iptv-manager/admin.html ]; then
        cp /www/luci-static/resources/view/iptv-manager/admin.html "$WWW_DIR/admin.html" 2>/dev/null || true
    fi

    if [ -f "$PLAYLIST_FILE" ]; then
        cp "$PLAYLIST_FILE" "$WWW_DIR/playlist.m3u" || { log_error "Failed to copy playlist"; return 1; }
    else
        echo "#EXTM3U" > "$WWW_DIR/playlist.m3u"
    fi

    # Symlink EPG for clients expecting /epg.xml
    ln -sf "$CGI_DIR/epg.cgi" "$WWW_DIR/epg.xml" 2>/dev/null || true

    generate_cgi
    generate_player
    generate_srv_cgi
}

# Запустить HTTP-сервер (procd)
server_start() {
    _prepare_www || return 1
    date +%s > "$STARTUP_TIME"

    if [ -x /etc/init.d/iptv-manager ]; then
        /etc/init.d/iptv-manager enable 2>/dev/null || true
        /etc/init.d/iptv-manager restart 2>/dev/null || /etc/init.d/iptv-manager start 2>/dev/null
    else
        log_error "init.d/iptv-manager missing"
        return 1
    fi

    local tries=0
    while [ "$tries" -lt "$SERVER_START_TRIES" ]; do
        tries=$((tries + 1))
        sleep 1
        if wget -q --timeout=1 -O /dev/null "http://127.0.0.1:$IPTV_PORT/" 2>/dev/null; then
            break
        fi
    done

    if wget -q --timeout=2 -O /dev/null "http://127.0.0.1:$IPTV_PORT/" 2>/dev/null; then
        log_info "Server started on port $IPTV_PORT ($tries attempts)"
        telegram_server_up 2>/dev/null || true
        echo_success "Сервер запущен! ($tries попыток)"
        return 0
    fi

    log_error "Server failed to start on port $IPTV_PORT"
    telegram_server_down 2>/dev/null || true
    echo_error "Ошибка: uhttpd не запустился. Проверьте: logread | grep iptv"
    return 1
}

# Остановить HTTP-сервер
server_stop() {
    if [ -x /etc/init.d/iptv-manager ]; then
        /etc/init.d/iptv-manager stop 2>/dev/null || true
    fi
    # Cleanup stray processes if any
    local pids
    pids=$(pgrep -f "uhttpd.*${IPTV_PORT}" 2>/dev/null || true)
    [ -n "$pids" ] && kill $pids 2>/dev/null || true
    rm -f "$HTTPD_PID"
    remove_watchdog 2>/dev/null || true
    log_info "Server stopped"
    echo_success "Сервер остановлен"
}

# Проверить статус сервера
server_status() {
    if [ -x /etc/init.d/iptv-manager ]; then
        case "$(/etc/init.d/iptv-manager status 2>/dev/null)" in
            *running*) echo "running"; return 0 ;;
        esac
    fi
    if [ -f "$HTTPD_PID" ] && kill -0 "$(cat "$HTTPD_PID" 2>/dev/null)" 2>/dev/null; then
        echo "running"
    elif pgrep -f "uhttpd.*${IPTV_PORT}" >/dev/null 2>&1; then
        echo "running"
    elif wget -q -O /dev/null --timeout=2 "http://127.0.0.1:$IPTV_PORT/" 2>/dev/null; then
        echo "running"
    else
        echo "stopped"
    fi
}

# Legacy stubs — procd respawn replaces watchdog
setup_watchdog() {
    remove_watchdog 2>/dev/null || true
    log_info "Watchdog not used (procd respawn)"
}

remove_watchdog() {
    kill "$(pgrep -f "iptv-watchdog")" 2>/dev/null || true
    if [ -f /etc/rc.local ]; then
        sed -i '/iptv-watchdog/d' /etc/rc.local 2>/dev/null || true
        sed -i '/IPTV Manager watchdog/d' /etc/rc.local 2>/dev/null || true
    fi
    rm -f /usr/bin/iptv-watchdog.sh
}
