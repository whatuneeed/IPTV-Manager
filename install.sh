#!/bin/sh
# ==========================================
# IPTV Manager v3.32.1 — Installer / Updater / Uninstaller
# Usage: wget -q -O - https://raw.githubusercontent.com/whatuneeed/IPTV-Manager/main/install.sh | sh
# Non-interactive: sh install.sh --non-interactive [--update|--uninstall]
# ==========================================

GREEN="\033[1;32m"; RED="\033[1;31m"; CYAN="\033[1;36m"; YELLOW="\033[1;33m"; NC="\033[0m"

echo_info() { echo -e "${CYAN}$1${NC}"; }
echo_success() { echo -e "${GREEN}✓ $1${NC}"; }
echo_error() { echo -e "${RED}✗ $1${NC}"; }
echo_step() { echo -e "\n${YELLOW}── $1 ──────────────────────────────${NC}"; }

REPO="whatuneeed/IPTV-Manager"
BRANCH="main"
RAW="https://raw.githubusercontent.com/${REPO}/${BRANCH}"
TMP_DIR="/tmp/iptv-install-$$"
IPTV_DIR="/etc/iptv"
BACKUP_DIR="/tmp/iptv-backup-$$"
NONINTERACTIVE=0
FORCE_ACTION=""

for arg in "$@"; do
    case "$arg" in
        --non-interactive|--yes|-y) NONINTERACTIVE=1 ;;
        --update) FORCE_ACTION="update" ;;
        --uninstall) FORCE_ACTION="uninstall" ;;
        --install) FORCE_ACTION="install" ;;
    esac
done

cleanup() {
    rm -rf "$TMP_DIR" "$BACKUP_DIR"
}

dl() {
    local src="$1" dst="$2"
    mkdir -p "$(dirname "$dst")" 2>/dev/null
    wget -q --timeout=15 --no-check-certificate -O "$dst" "${RAW}/${src}" 2>/dev/null && [ -s "$dst" ]
}

is_installed() {
    [ -f /usr/share/iptv-manager/IPTV-Manager.sh ] || \
    [ -f /etc/iptv/IPTV-Manager.sh ] || \
    [ -f /etc/init.d/iptv-manager ]
}

get_status() {
    if is_installed; then
        local ch=0 port=8082
        [ -f "$IPTV_DIR/defaults.conf" ] && . "$IPTV_DIR/defaults.conf"
        port="${IPTV_PORT:-8082}"
        [ -f "$IPTV_DIR/playlist.m3u" ] && ch=$(grep -c "^#EXTINF" "$IPTV_DIR/playlist.m3u" 2>/dev/null)
        [ -z "$ch" ] && ch=0
        local srv="❌ Остановлен"
        pgrep -f "uhttpd.*${port}" >/dev/null 2>&1 && srv="✅ Запущен"
        echo "$ch|$srv|$port"
    else
        echo "0|not_installed|8082"
    fi
}

download_files() {
    echo_step "Загрузка файлов"
    mkdir -p "$TMP_DIR"

    local FILES="
luci-app-iptv-manager/root/usr/share/iptv-manager/IPTV-Manager.sh:usr/share/iptv-manager/IPTV-Manager.sh
luci-app-iptv-manager/root/usr/share/iptv-manager/scheduler-daemon.sh:usr/share/iptv-manager/scheduler-daemon.sh
luci-app-iptv-manager/root/usr/share/iptv-manager/generate-assets.sh:usr/share/iptv-manager/generate-assets.sh
luci-app-iptv-manager/root/usr/share/iptv-manager/defaults.conf:usr/share/iptv-manager/defaults.conf
luci-app-iptv-manager/root/usr/share/iptv-manager/player.html:usr/share/iptv-manager/player.html
luci-app-iptv-manager/root/usr/share/iptv-manager/admin.html:usr/share/iptv-manager/admin.html
luci-app-iptv-manager/root/usr/share/iptv-manager/vendor/hls.min.js:usr/share/iptv-manager/vendor/hls.min.js
luci-app-iptv-manager/root/usr/share/iptv-manager/lib/core.sh:usr/share/iptv-manager/lib/core.sh
luci-app-iptv-manager/root/usr/share/iptv-manager/lib/logger.sh:usr/share/iptv-manager/lib/logger.sh
luci-app-iptv-manager/root/usr/share/iptv-manager/lib/playlist.sh:usr/share/iptv-manager/lib/playlist.sh
luci-app-iptv-manager/root/usr/share/iptv-manager/lib/epg.sh:usr/share/iptv-manager/lib/epg.sh
luci-app-iptv-manager/root/usr/share/iptv-manager/lib/server.sh:usr/share/iptv-manager/lib/server.sh
luci-app-iptv-manager/root/usr/share/iptv-manager/lib/scheduler.sh:usr/share/iptv-manager/lib/scheduler.sh
luci-app-iptv-manager/root/usr/share/iptv-manager/lib/security.sh:usr/share/iptv-manager/lib/security.sh
luci-app-iptv-manager/root/usr/share/iptv-manager/lib/cgi.sh:usr/share/iptv-manager/lib/cgi.sh
luci-app-iptv-manager/root/usr/share/iptv-manager/lib/telegram.sh:usr/share/iptv-manager/lib/telegram.sh
luci-app-iptv-manager/root/usr/share/iptv-manager/lib/catchup.sh:usr/share/iptv-manager/lib/catchup.sh
luci-app-iptv-manager/root/etc/init.d/iptv-manager:etc/init.d/iptv-manager
luci-app-iptv-manager/root/etc/uci-defaults/99-luci-iptv-manager:etc/uci-defaults/99-luci-iptv-manager
luci-app-iptv-manager/root/usr/share/luci/menu.d/luci-app-iptv-manager.json:usr/share/luci/menu.d/luci-app-iptv-manager.json
luci-app-iptv-manager/root/usr/share/rpcd/acl.d/luci-app-iptv-manager.json:usr/share/rpcd/acl.d/luci-app-iptv-manager.json
luci-app-iptv-manager/htdocs/luci-static/resources/view/iptv-manager/srv.cgi:www/luci-static/resources/view/iptv-manager/srv.cgi
luci-app-iptv-manager/htdocs/luci-static/resources/view/iptv-manager/srv.html:www/luci-static/resources/view/iptv-manager/srv.html
luci-app-iptv-manager/htdocs/luci-static/resources/view/iptv-manager/app.js:www/luci-static/resources/view/iptv-manager/app.js
luci-app-iptv-manager/root/usr/share/iptv-manager/player.html:etc/iptv/player.html
"

    local ok=0 fail=0
    for line in $FILES; do
        [ -z "$line" ] && continue
        local src dst
        src=$(echo "$line" | cut -d: -f1)
        dst=$(echo "$line" | cut -d: -f2)
        if dl "$src" "$TMP_DIR/$dst"; then
            ok=$((ok + 1))
        else
            fail=$((fail + 1))
            echo_error "FAIL: $src"
        fi
    done

    echo_success "Загружено: $ok файлов (ошибок: $fail)"
    [ "$ok" -lt 12 ] && return 1
    return 0
}

install_files() {
    echo_step "Установка"

    mkdir -p /usr/share/iptv-manager/lib /usr/share/iptv-manager/vendor "$IPTV_DIR"

    cp "$TMP_DIR/usr/share/iptv-manager/IPTV-Manager.sh" /usr/share/iptv-manager/IPTV-Manager.sh
    chmod 755 /usr/share/iptv-manager/IPTV-Manager.sh
    [ -f "$TMP_DIR/usr/share/iptv-manager/scheduler-daemon.sh" ] && {
        cp "$TMP_DIR/usr/share/iptv-manager/scheduler-daemon.sh" /usr/share/iptv-manager/scheduler-daemon.sh
        chmod 755 /usr/share/iptv-manager/scheduler-daemon.sh
    }
    [ -f "$TMP_DIR/usr/share/iptv-manager/generate-assets.sh" ] && {
        cp "$TMP_DIR/usr/share/iptv-manager/generate-assets.sh" /usr/share/iptv-manager/generate-assets.sh
        chmod 755 /usr/share/iptv-manager/generate-assets.sh
    }
    # Strip CRLF from shell scripts (never sed -i a running script)
    find /usr/share/iptv-manager -type f \( -name '*.sh' -o -name 'IPTV-Manager.sh' \) -exec sed -i 's/\r$//' {} \; 2>/dev/null || true
    [ -f /etc/init.d/iptv-manager ] && sed -i 's/\r$//' /etc/init.d/iptv-manager 2>/dev/null || true
    [ -f "$TMP_DIR/usr/share/iptv-manager/defaults.conf" ] && \
        cp "$TMP_DIR/usr/share/iptv-manager/defaults.conf" /usr/share/iptv-manager/defaults.conf

    for f in core.sh logger.sh playlist.sh epg.sh server.sh scheduler.sh security.sh cgi.sh telegram.sh catchup.sh; do
        [ -f "$TMP_DIR/usr/share/iptv-manager/lib/$f" ] && {
            cp "$TMP_DIR/usr/share/iptv-manager/lib/$f" /usr/share/iptv-manager/lib/$f
            chmod 644 /usr/share/iptv-manager/lib/$f
        }
    done
    echo_success "Модули: /usr/share/iptv-manager/"

    for f in player.html admin.html; do
        [ -f "$TMP_DIR/usr/share/iptv-manager/$f" ] && \
            cp "$TMP_DIR/usr/share/iptv-manager/$f" /usr/share/iptv-manager/$f
    done
    [ -f "$TMP_DIR/usr/share/iptv-manager/vendor/hls.min.js" ] && \
        cp "$TMP_DIR/usr/share/iptv-manager/vendor/hls.min.js" /usr/share/iptv-manager/vendor/hls.min.js

    [ -f "$TMP_DIR/etc/init.d/iptv-manager" ] && {
        cp "$TMP_DIR/etc/init.d/iptv-manager" /etc/init.d/iptv-manager
        chmod 755 /etc/init.d/iptv-manager
        echo_success "Init-скрипт"
    }

    [ -f "$TMP_DIR/etc/uci-defaults/99-luci-iptv-manager" ] && {
        cp "$TMP_DIR/etc/uci-defaults/99-luci-iptv-manager" /etc/uci-defaults/99-luci-iptv-manager
        chmod 755 /etc/uci-defaults/99-luci-iptv-manager
    }

    [ -f "$TMP_DIR/usr/share/luci/menu.d/luci-app-iptv-manager.json" ] && {
        mkdir -p /usr/share/luci/menu.d
        cp "$TMP_DIR/usr/share/luci/menu.d/luci-app-iptv-manager.json" /usr/share/luci/menu.d/luci-app-iptv-manager.json
    }
    [ -f "$TMP_DIR/usr/share/rpcd/acl.d/luci-app-iptv-manager.json" ] && {
        mkdir -p /usr/share/rpcd/acl.d
        cp "$TMP_DIR/usr/share/rpcd/acl.d/luci-app-iptv-manager.json" /usr/share/rpcd/acl.d/luci-app-iptv-manager.json
        chmod 644 /usr/share/rpcd/acl.d/luci-app-iptv-manager.json
    }

    mkdir -p /www/luci-static/resources/view/iptv-manager
    for f in srv.cgi srv.html app.js; do
        [ -f "$TMP_DIR/www/luci-static/resources/view/iptv-manager/$f" ] && \
            cp "$TMP_DIR/www/luci-static/resources/view/iptv-manager/$f" /www/luci-static/resources/view/iptv-manager/$f
    done
    # Single source: share/admin.html → LuCI static (no duplicate in repo)
    if [ -f /usr/share/iptv-manager/admin.html ]; then
        cp /usr/share/iptv-manager/admin.html /www/luci-static/resources/view/iptv-manager/admin.html
    elif [ -f "$TMP_DIR/usr/share/iptv-manager/admin.html" ]; then
        cp "$TMP_DIR/usr/share/iptv-manager/admin.html" /www/luci-static/resources/view/iptv-manager/admin.html
    fi
    chmod 755 /www/luci-static/resources/view/iptv-manager/srv.cgi 2>/dev/null
    # Drop legacy redirect views from older installs
    rm -f /www/luci-static/resources/view/iptv-manager/iptv.js \
          /www/luci-static/resources/view/iptv-manager/player.js \
          /www/luci-static/resources/view/iptv-manager/server.js 2>/dev/null || true
    if [ ! -s /www/luci-static/resources/view/iptv-manager/app.js ]; then
        echo_error "app.js missing — retrying download"
        dl "luci-app-iptv-manager/htdocs/luci-static/resources/view/iptv-manager/app.js" \
            /www/luci-static/resources/view/iptv-manager/app.js || true
    fi
    [ -s /www/luci-static/resources/view/iptv-manager/app.js ] || {
        echo_error "CRITICAL: /www/luci-static/resources/view/iptv-manager/app.js not installed"
        return 1
    }
    [ -s /www/luci-static/resources/view/iptv-manager/admin.html ] || {
        echo_error "CRITICAL: admin.html not copied to LuCI path"
        return 1
    }
    [ -f /usr/share/luci/menu.d/luci-app-iptv-manager.json ] || {
        echo_error "CRITICAL: LuCI menu json missing"
        return 1
    }
    # Drop LuCI module cache so new views are picked up
    rm -rf /tmp/luci-modulecache /tmp/luci-indexcache* /tmp/luci-*cache* 2>/dev/null || true
    echo_success "LuCI views (app.js + admin from share)"

    [ -f "$TMP_DIR/etc/iptv/player.html" ] && cp "$TMP_DIR/etc/iptv/player.html" "$IPTV_DIR/player.html"
    [ -f /usr/share/iptv-manager/player.html ] && cp /usr/share/iptv-manager/player.html "$IPTV_DIR/player.html"
    [ -f /usr/share/iptv-manager/admin.html ] && cp /usr/share/iptv-manager/admin.html "$IPTV_DIR/admin.html"

    # Remove legacy monolith / stray watchdog
    rm -f /etc/iptv/IPTV-Manager.sh /usr/bin/iptv-watchdog.sh
    sed -i '/iptv-watchdog/d' /etc/rc.local 2>/dev/null || true

    ln -sf /usr/share/iptv-manager/IPTV-Manager.sh /usr/bin/iptv 2>/dev/null
    echo_success "CLI: /usr/bin/iptv"
}

backup_configs() {
    mkdir -p "$BACKUP_DIR"
    for f in iptv.conf epg.conf schedule.conf security.conf favorites.json provider.conf playlist.m3u telegram.conf ip_whitelist.txt defaults.conf; do
        [ -f "$IPTV_DIR/$f" ] && cp "$IPTV_DIR/$f" "$BACKUP_DIR/$f"
    done
    echo_success "Конфиги сохранены"
}

restore_configs() {
    if [ -d "$BACKUP_DIR" ]; then
        for f in "$BACKUP_DIR"/*; do
            [ -f "$f" ] && cp "$f" "$IPTV_DIR/"
        done
        chmod 600 "$IPTV_DIR/security.conf" "$IPTV_DIR/telegram.conf" 2>/dev/null || true
        echo_success "Конфиги восстановлены"
    fi
}

generate_and_start() {
    echo_step "Запуск сервера"
    [ -f "$IPTV_DIR/playlist.m3u" ] || echo "#EXTM3U" > "$IPTV_DIR/playlist.m3u"
    mkdir -p /www/iptv /www/iptv/cgi-bin /www/cgi-bin
    cp "$IPTV_DIR/playlist.m3u" /www/iptv/playlist.m3u 2>/dev/null

    if [ -x /usr/share/iptv-manager/generate-assets.sh ]; then
        sh /usr/share/iptv-manager/generate-assets.sh || {
            echo_error "Не удалось сгенерировать CGI"
            return 1
        }
    else
        sh /usr/share/iptv-manager/IPTV-Manager.sh --server || {
            echo_error "Не удалось сгенерировать CGI (--server)"
            return 1
        }
    fi
    if [ ! -f /www/iptv/cgi-bin/admin.cgi ] || [ ! -f /www/iptv/admin.html ] || [ ! -f /www/iptv/player.html ]; then
        echo_error "Файлы CGI/HTML отсутствуют в /www/iptv"
        ls -la /www/iptv /www/iptv/cgi-bin 2>/dev/null || true
        return 1
    fi
    [ -f /www/iptv/cgi-bin/playlist.cgi ] || {
        echo_error "CRITICAL: playlist.cgi missing"
        return 1
    }
    [ -f /www/iptv/cgi-bin/playlist_proxy.cgi ] || {
        echo_error "CRITICAL: playlist_proxy.cgi missing"
        return 1
    }
    echo_success "CGI сгенерированы"

    /etc/init.d/iptv-manager enable 2>/dev/null
    [ -f /etc/uci-defaults/99-luci-iptv-manager ] && /etc/uci-defaults/99-luci-iptv-manager 2>/dev/null
    /etc/init.d/rpcd restart 2>/dev/null
    /etc/init.d/iptv-manager restart 2>/dev/null || /etc/init.d/iptv-manager start 2>/dev/null
    sleep 3

    local LAN_IP port=8082
    LAN_IP=$(uci get network.lan.ipaddr 2>/dev/null | cut -d/ -f1)
    [ -z "$LAN_IP" ] && LAN_IP="192.168.1.1"
    [ -f "$IPTV_DIR/defaults.conf" ] && . "$IPTV_DIR/defaults.conf"
    port="${IPTV_PORT:-8082}"

    if wget -q --timeout=3 -O /dev/null "http://127.0.0.1:${port}/" 2>/dev/null \
       && wget -q --timeout=3 -O /dev/null "http://127.0.0.1:${port}/cgi-bin/admin.cgi?action=health" 2>/dev/null; then
        echo_success "Сервер запущен: http://$LAN_IP:$port"
    else
        echo_error "Сервер или admin.cgi не отвечает"
        echo_info "  /etc/init.d/iptv-manager restart"
        echo_info "  sh /usr/share/iptv-manager/generate-assets.sh"
        return 1
    fi
}

# Thorough purge — used by CLI and admin CGI
iptv_purge_all() {
    /etc/init.d/iptv-manager stop 2>/dev/null || true
    kill "$(pgrep -f 'uhttpd.*8082')" 2>/dev/null || true
    kill "$(pgrep -f 'iptv-scheduler')" 2>/dev/null || true
    kill "$(pgrep -f 'iptv-watchdog')" 2>/dev/null || true
    kill "$(pgrep -f 'scheduler-daemon')" 2>/dev/null || true
    sleep 1

    # Package / runtime
    rm -rf /usr/share/iptv-manager
    rm -rf /etc/iptv
    rm -rf /www/iptv
    rm -rf /www/luci-static/resources/view/iptv-manager
    rm -f /usr/share/luci/menu.d/luci-app-iptv-manager.json
    rm -f /usr/share/rpcd/acl.d/luci-app-iptv-manager.json
    rm -f /www/cgi-bin/srv.cgi /www/cgi-bin/srv.html
    rm -f /etc/init.d/iptv-manager
    rm -f /etc/uci-defaults/99-luci-iptv-manager
    rm -f /etc/config/iptv_uhttpd /etc/config/iptv

    # Binaries / hooks
    rm -f /usr/bin/iptv-watchdog.sh /usr/bin/iptv
    sed -i '/iptv-watchdog/d;/iptv-manager/d;/iptv-scheduler/d' /etc/rc.local 2>/dev/null || true

    # PIDs / temp / leftover junk
    rm -f /var/run/iptv-httpd.pid /var/run/iptv-scheduler.pid
    rm -rf /tmp/iptv-restore-* 2>/dev/null || true
    rm -f /tmp/iptv-* /tmp/epg-dl.tmp /tmp/rf_tmp 2>/dev/null || true
    rm -f /tmp/iptv-epg.xml /tmp/iptv-epg.xml.gz /tmp/iptv-blocked-* 2>/dev/null || true

    # opkg residue (if installed as .ipk)
    rm -f /usr/lib/opkg/info/luci-app-iptv-manager.* 2>/dev/null || true
    rm -rf /usr/lib/opkg/info/luci-app-iptv-manager 2>/dev/null || true

    # LuCI caches so menu disappears
    rm -rf /tmp/luci-modulecache /tmp/luci-indexcache* /tmp/luci-*cache* 2>/dev/null || true

    uci -q delete iptv 2>/dev/null || true
    uci -q commit iptv 2>/dev/null || true
    /etc/init.d/rpcd restart 2>/dev/null || true
}

full_uninstall() {
    echo_step "Полное удаление IPTV Manager"
    if [ "$NONINTERACTIVE" -ne 1 ]; then
        echo -ne "${YELLOW}Удалить IPTV Manager полностью (с подчисткой)? (y/N): ${NC}"
        read ans </dev/tty 2>/dev/null || ans="n"
        case "$ans" in y|Y) ;; *) echo_info "Отмена"; return ;; esac
    fi

    echo_info "Остановка и подчистка..."
    iptv_purge_all
    echo_success "IPTV Manager полностью удалён"
}

do_install() {
    echo_info "Установка IPTV Manager..."
    download_files || { cleanup; exit 1; }
    install_files
    cleanup
    generate_and_start
    local LAN_IP
    LAN_IP=$(uci get network.lan.ipaddr 2>/dev/null | cut -d/ -f1)
    [ -z "$LAN_IP" ] && LAN_IP="192.168.1.1"
    echo ""
    echo -e "${GREEN}══════════════════════════════════════════${NC}"
    echo -e "  ${GREEN}IPTV Manager v3.32.1 установлен!${NC}"
    echo -e "${GREEN}══════════════════════════════════════════${NC}"
    echo -e "  Админка: ${CYAN}http://$LAN_IP:8082/cgi-bin/admin.cgi${NC}"
    echo -e "  Плеер: ${CYAN}http://$LAN_IP:8082/player.html${NC}"
    echo -e "  CLI: ${CYAN}iptv${NC}"
}

do_update() {
    echo_info "Обновление IPTV Manager..."
    backup_configs
    download_files || { cleanup; exit 1; }
    install_files
    restore_configs
    cleanup
    generate_and_start
    echo_success "Обновление завершено!"
}

LAN_IP=$(uci get network.lan.ipaddr 2>/dev/null | cut -d/ -f1)
[ -z "$LAN_IP" ] && LAN_IP="192.168.1.1"

# Non-interactive path
if [ -n "$FORCE_ACTION" ]; then
    case "$FORCE_ACTION" in
        install) do_install; exit 0 ;;
        update) do_update; exit 0 ;;
        uninstall) NONINTERACTIVE=1; full_uninstall; cleanup; exit 0 ;;
    esac
fi

if [ "$NONINTERACTIVE" -eq 1 ]; then
    if is_installed; then do_update; else do_install; fi
    exit 0
fi

read_choice() {
    echo -ne "${YELLOW}> ${NC}"
    if ! read choice </dev/tty 2>/dev/null; then
        echo_error "Нет TTY. Используйте: sh install.sh --non-interactive"
        cleanup
        exit 1
    fi
}

echo -e "${GREEN}══════════════════════════════════════════${NC}"
echo -e "     ${GREEN}IPTV Manager v3.32.1${NC}"
echo -e "${GREEN}══════════════════════════════════════════${NC}"

if is_installed; then
    STATUS=$(get_status)
    CH=$(echo "$STATUS" | cut -d'|' -f1)
    SRV=$(echo "$STATUS" | cut -d'|' -f2)
    PORT=$(echo "$STATUS" | cut -d'|' -f3)
    echo ""
    echo -e "  Каналов: ${CYAN}$CH${NC}"
    echo -e "  Сервер: $SRV"
    echo -e "  http://$LAN_IP:$PORT"
    echo ""
    echo -e "  ${CYAN}1) Обновить${NC}"
    echo -e "  ${CYAN}2) Полностью удалить${NC}"
    echo -e "  ${CYAN}0) Выход${NC}"
    echo ""
    read_choice
    case "$choice" in
        1) do_update ;;
        2) full_uninstall; cleanup ;;
        *) echo_info "Отмена"; cleanup; exit 0 ;;
    esac
else
    echo ""
    echo -e "  ${CYAN}1) Установить${NC}"
    echo -e "  ${CYAN}0) Выход${NC}"
    echo ""
    read_choice
    case "$choice" in
        1) do_install ;;
        *) echo_info "Отмена"; cleanup; exit 0 ;;
    esac
fi
