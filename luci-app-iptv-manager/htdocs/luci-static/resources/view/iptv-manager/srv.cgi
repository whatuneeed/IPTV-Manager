#!/bin/sh
# LuCI srv.cgi — start/stop/status via procd; mutating actions need token/basic
SEC=/etc/iptv/security.conf
PID=/var/run/iptv-httpd.pid
PORT=8082
[ -f /etc/iptv/defaults.conf ] && . /etc/iptv/defaults.conf
PORT="${IPTV_PORT:-8082}"

HDR() { printf 'Content-Type: text/html; charset=utf-8\r\n\r\n'; }
JSON() { printf 'Content-Type: application/json\r\n\r\n'; }

auth_ok() {
    # Allow when no credentials configured (LAN open)
    [ -f "$SEC" ] || return 0
    . "$SEC" 2>/dev/null
    [ -z "${API_TOKEN:-}" ] && [ -z "${ADMIN_USER:-}" ] && return 0
    [ -n "${API_TOKEN:-}" ] && [ "${HTTP_X_API_TOKEN:-}" = "$API_TOKEN" ] && return 0
    case "${HTTP_AUTHORIZATION:-}" in
        Basic\ *)
            [ -n "${ADMIN_USER:-}" ] || return 1
            _b64=$(echo "$HTTP_AUTHORIZATION" | sed 's/Basic //')
            CREDS=$(echo "$_b64" | busybox base64 -d 2>/dev/null) || CREDS=""
            U=$(echo "$CREDS" | cut -d: -f1); P=$(echo "$CREDS" | cut -d: -f2-)
            [ "$U" = "$ADMIN_USER" ] && [ "$P" = "$ADMIN_PASS" ] && return 0
            ;;
    esac
    return 1
}

ACT=$(echo "$QUERY_STRING" | sed -n 's/.*action=\([^&]*\).*/\1/p')
case "$ACT" in
    start)
        JSON
        auth_ok || { printf '{"ok":false,"error":"unauthorized"}'; exit 0; }
        /etc/init.d/iptv-manager restart >/dev/null 2>&1 &
        printf '{"ok":true}'
        ;;
    stop)
        JSON
        auth_ok || { printf '{"ok":false,"error":"unauthorized"}'; exit 0; }
        /etc/init.d/iptv-manager stop >/dev/null 2>&1 &
        printf '{"ok":true}'
        ;;
    status)
        JSON
        if /etc/init.d/iptv-manager status 2>/dev/null | grep -q running; then
            printf '{"ok":true,"running":true}'
        elif [ -f "$PID" ] && kill -0 "$(cat "$PID" 2>/dev/null)" 2>/dev/null; then
            printf '{"ok":true,"running":true}'
        elif wget -q -O /dev/null --timeout=2 "http://127.0.0.1:${PORT}/" 2>/dev/null; then
            printf '{"ok":true,"running":true}'
        else
            printf '{"ok":true,"running":false}'
        fi
        ;;
    *)
        HDR
        if [ -f /www/luci-static/resources/view/iptv-manager/srv.html ]; then
            cat /www/luci-static/resources/view/iptv-manager/srv.html
        else
            echo "<h3>srv.html not found</h3>"
        fi
        ;;
esac
