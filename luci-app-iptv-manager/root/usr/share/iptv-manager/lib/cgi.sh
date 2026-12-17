#!/bin/sh
# ==========================================
# IPTV Manager — CGI module
# Генерация admin.cgi (API only, HTML из файла)
# ==========================================

cgi_generate_admin() {
    local output="${1:-/www/iptv/cgi-bin/admin.cgi}"
    mkdir -p "$(dirname "$output")" || { log_error "Failed to create CGI dir"; return 1; }

    cat > "$output" << 'ADMINCGI'
#!/bin/sh
# IPTV Manager Admin CGI — v3.32.2 (API only)
HOME="/usr/share/iptv-manager"
PL="/etc/iptv/playlist.m3u"
EC="/etc/iptv/iptv.conf"
EGZ="/tmp/iptv-epg.xml.gz"
EXC="/etc/iptv/epg.conf"
SC="/etc/iptv/schedule.conf"
FAV="/etc/iptv/favorites.json"
SEC="/etc/iptv/security.conf"
WL="/etc/iptv/ip_whitelist.txt"
IPTV_PORT="${IPTV_PORT:-8082}"
GITHUB_REPO="${GITHUB_REPO:-whatuneeed/IPTV-Manager}"
GITHUB_BRANCH="${GITHUB_BRANCH:-main}"
PKG_RAW="https://raw.githubusercontent.com/${GITHUB_REPO}/${GITHUB_BRANCH}/luci-app-iptv-manager/root/usr/share/iptv-manager"
MAX_BODY=1048576
CUR_VER="3.32.2"

wget_opt() { local o="-q --timeout=15"; wget --help 2>&1 | grep -q "no-check-certificate" && o="$o --no-check-certificate"; echo "$o"; }
hdr() { printf 'Content-Type: text/html; charset=utf-8\r\n\r\n'; }
json_hdr() { printf 'Content-Type: application/json\r\n\r\n'; }

_validate_cgi_url() { case "$1" in http://*|https://*|rtsp://*|rtmp://*|udp://*|rtp://*) return 0;;*) return 1;;esac; }
_sanitize_cgi_str() { printf '%s' "$1" | tr -cd 'A-Za-z0-9._:/=+@ ?&%#~,-' | head -c 500; }
_sanitize_cgi_url() { printf '%s' "$1" | tr -cd 'A-Za-z0-9._:/=+?&%#@~,-' | head -c 2000; }
_sanitize_cgi_idx() { case "$1" in ''|*[!0-9]*) echo "0";;*) echo "$1";;esac; }
_is_interval() { case "$1" in 0|1|6|12|24) return 0;;*) return 1;;esac; }
_cfg_escape() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g; s/`/\\`/g; s/\$/\\$/g'; }
_urldecode() { echo "$1" | sed 's/%2F/\//g;s/%3A/:/g;s/%3D/=/g;s/%3F/?/g;s/%26/\&/g;s/%2B/+/g;s/%25/%/g;s/+/ /g'; }

# Rewrite iptv.conf preserving known keys; extra KEY=val pairs override.
_write_iptv_conf() {
    . "$EC" 2>/dev/null || true
    _t="${PLAYLIST_TYPE:-url}"
    _u="${PLAYLIST_URL:-}"
    _s="${PLAYLIST_SOURCE:-}"
    _n="${PLAYLIST_NAME:-}"
    _c="${PLAYLIST_CACHE:-1}"
    while [ "$#" -ge 2 ]; do
        case "$1" in
            PLAYLIST_TYPE) _t="$2" ;;
            PLAYLIST_URL) _u="$2" ;;
            PLAYLIST_SOURCE) _s="$2" ;;
            PLAYLIST_NAME) _n="$2" ;;
            PLAYLIST_CACHE) _c="$2" ;;
        esac
        shift 2
    done
    case "$_c" in 0|1) ;; *) _c=1 ;; esac
    printf 'PLAYLIST_TYPE="%s"\nPLAYLIST_URL="%s"\nPLAYLIST_SOURCE="%s"\nPLAYLIST_NAME="%s"\nPLAYLIST_CACHE="%s"\n' \
        "$(_cfg_escape "$_t")" "$(_cfg_escape "$_u")" "$(_cfg_escape "$_s")" \
        "$(_cfg_escape "$_n")" "$(_cfg_escape "$_c")" > "$EC"
}

_clear_local_playlist() {
    rm -f "$PL" /www/iptv/channels.json
    # Keep empty stub so tools that expect a file do not break
    echo "#EXTM3U" > "$PL"
}

_write_epg_conf() {
    . "$EXC" 2>/dev/null || true
    _eu="${EPG_URL:-}"
    _ec="${EPG_CACHE:-1}"
    while [ "$#" -ge 2 ]; do
        case "$1" in
            EPG_URL) _eu="$2" ;;
            EPG_CACHE) _ec="$2" ;;
        esac
        shift 2
    done
    case "$_ec" in 0|1) ;; *) _ec=1 ;; esac
    printf 'EPG_URL="%s"\nEPG_CACHE="%s"\n' "$(_cfg_escape "$_eu")" "$(_cfg_escape "$_ec")" > "$EXC"
}

_clear_local_epg() {
    rm -f "$EGZ" /tmp/epg-dl.tmp /tmp/iptv-epg-dl.xml
}

auth_fail() { printf 'Status: 401 Unauthorized\r\nWWW-Authenticate: Basic realm="IPTV Manager"\r\nContent-Type: application/json\r\n\r\n{"status":"error","message":"Unauthorized"}\r\n'; exit 0; }
rate_fail() { printf 'Status: 429 Too Many Requests\r\nContent-Type: application/json\r\n\r\n{"status":"error","message":"Rate limit"}\r\n'; exit 0; }
forbid() { printf 'Status: 403 Forbidden\r\nContent-Type: application/json\r\n\r\n{"status":"error","message":"Forbidden"}\r\n'; exit 0; }

_ip_whitelist() {
    [ -s "$WL" ] || return 0
    ip=$(echo "${REMOTE_ADDR%:*}" | tr -cd '0-9a-fA-F:.')
    grep -qx "$ip" "$WL" 2>/dev/null || return 1
}

_rate_limit() {
    ip=$(echo "${REMOTE_ADDR:-unknown}" | tr -cd '0-9a-fA-F:.')
    [ -z "$ip" ] && ip="unknown"
    now=$(date +%s)
    block_file="/tmp/iptv-blocked-$ip"
    rate_file="/var/run/iptv-ratelimit-$ip"
    if [ -f "$block_file" ] && [ "$(cat "$block_file")" -gt "$now" ] 2>/dev/null; then return 1; fi
    mkdir -p /var/run 2>/dev/null
    [ -f "$rate_file" ] || : > "$rate_file"
    recent=$(awk -v n="$now" 'BEGIN{c=0}{if($1>n-60)c++}END{print c+0}' "$rate_file" 2>/dev/null)
    echo "$now" >> "$rate_file"
    awk -v n="$now" '{if($1>n-60)print}' "$rate_file" > "/tmp/rf_tmp.$$" 2>/dev/null && mv "/tmp/rf_tmp.$$" "$rate_file"
    [ "$recent" -ge 60 ] 2>/dev/null && { echo "$((now + 300))" > "$block_file"; return 1; }
    return 0
}

check_auth() {
    [ -f "$SEC" ] || return 0
    . "$SEC" 2>/dev/null
    [ -z "$ADMIN_USER" ] && [ -z "$ADMIN_PASS" ] && return 0
    AUTH="${HTTP_AUTHORIZATION:-}"
    case "$AUTH" in
        Basic\ *)
            _b64=$(echo "$AUTH" | sed 's/Basic //')
            CREDS=$(echo "$_b64" | busybox base64 -d 2>/dev/null) || \
            CREDS=$(echo "$_b64" | openssl enc -base64 -d 2>/dev/null) || \
            CREDS=$(echo "$_b64" | base64 -d 2>/dev/null) || CREDS=""
            U=$(echo "$CREDS" | cut -d: -f1); P=$(echo "$CREDS" | cut -d: -f2-)
            [ "$U" = "$ADMIN_USER" ] && [ "$P" = "$ADMIN_PASS" ] && return 0 ;;
    esac
    auth_fail
}

check_api_token() {
    [ -f "$SEC" ] || return 0
    . "$SEC" 2>/dev/null
    [ -z "$API_TOKEN" ] && return 0
    [ "${HTTP_X_API_TOKEN:-}" = "$API_TOKEN" ] && return 0
    # Also accept Basic when password auth is configured
    [ -n "$ADMIN_USER" ] && [ -n "$ADMIN_PASS" ] && {
        AUTH="${HTTP_AUTHORIZATION:-}"
        case "$AUTH" in Basic\ *) return 0 ;; esac
    }
    auth_fail
}

# Require auth OR token for mutating/sensitive actions when either is configured
require_protect() {
    [ -f "$SEC" ] || return 0
    . "$SEC" 2>/dev/null
    [ -z "$ADMIN_USER" ] && [ -z "$ADMIN_PASS" ] && [ -z "$API_TOKEN" ] && return 0
    if [ -n "$API_TOKEN" ] && [ "${HTTP_X_API_TOKEN:-}" = "$API_TOKEN" ]; then return 0; fi
    if [ -n "$ADMIN_USER" ] && [ -n "$ADMIN_PASS" ]; then
        AUTH="${HTTP_AUTHORIZATION:-}"
        case "$AUTH" in
            Basic\ *)
                _b64=$(echo "$AUTH" | sed 's/Basic //')
                CREDS=$(echo "$_b64" | busybox base64 -d 2>/dev/null) || CREDS=""
                U=$(echo "$CREDS" | cut -d: -f1); P=$(echo "$CREDS" | cut -d: -f2-)
                [ "$U" = "$ADMIN_USER" ] && [ "$P" = "$ADMIN_PASS" ] && return 0 ;;
        esac
    fi
    auth_fail
}

[ -f "$HOME/lib/catchup.sh" ] && . "$HOME/lib/catchup.sh" 2>/dev/null

METHOD="${REQUEST_METHOD:-GET}"
QUERY="${QUERY_STRING:-}"
CL="${CONTENT_LENGTH:-0}"
case "$CL" in ''|*[!0-9]*) CL=0 ;; esac
[ "$CL" -gt "$MAX_BODY" ] 2>/dev/null && CL="$MAX_BODY"
POST_DATA=""
# Binary restore: write body straight to file (shell vars corrupt gzip)
_QS_ACTION=$(echo "$QUERY" | sed -n 's/.*action=\([^&]*\).*/\1/p')
if [ "$METHOD" = "POST" ] && [ "$CL" -gt 0 ] 2>/dev/null; then
    if [ "$_QS_ACTION" = "import" ]; then
        dd bs=1 count="$CL" of=/tmp/iptv-restore.tar.gz 2>/dev/null
    else
        POST_DATA=$(dd bs=1 count="$CL" 2>/dev/null)
    fi
fi

ACTION=""
case "$METHOD" in
    GET) ACTION=$(echo "$QUERY" | sed -n 's/.*action=\([^&]*\).*/\1/p') ;;
    POST)
        ACTION=$(echo "$POST_DATA" | sed -n 's/.*action=\([^&]*\).*/\1/p')
        [ -z "$ACTION" ] && ACTION="$_QS_ACTION"
        ;;
esac

# Health — no auth, before other gates
if [ "$ACTION" = "health" ]; then
    json_hdr
    . "$EC" 2>/dev/null || true
    . "$EXC" 2>/dev/null || true
    . "$SEC" 2>/dev/null || true
    _srv="stopped"; wget -q --timeout=2 -O /dev/null "http://127.0.0.1:${IPTV_PORT}/" 2>/dev/null && _srv="ok"
    _pl="missing"
    if [ "${PLAYLIST_CACHE:-1}" = "0" ] && [ -n "$PLAYLIST_URL" ]; then
        _pl="link"
    elif [ -f "$PL" ] && [ -s "$PL" ]; then
        _pl="ok"
    fi
    _epg="missing"
    if [ "${EPG_CACHE:-1}" = "0" ] && [ -n "$EPG_URL" ]; then
        _epg="link"
    elif [ -f "$EGZ" ] && [ -s "$EGZ" ]; then
        _epg="ok"
    fi
    _uptxt="--"
    if [ -f /tmp/iptv-start.ts ]; then
        _sn=$(cat /tmp/iptv-start.ts 2>/dev/null); _now=$(date +%s)
        [ -n "$_sn" ] && [ "$_sn" -lt "$_now" ] 2>/dev/null && {
            _diff=$((_now - _sn)); _id=$((_diff / 86400)); _ih=$(((_diff % 86400) / 3600)); _im=$(((_diff % 3600) / 60))
            _uptxt=""; [ "$_id" -gt 0 ] && _uptxt="${_id}d "; _uptxt="${_uptxt}${_ih}h ${_im}m"
        }
    fi
    _purl=$(printf '%s' "${PLAYLIST_URL:-}" | sed 's/\\/\\\\/g;s/"/\\"/g')
    _eurl=$(printf '%s' "${EPG_URL:-}" | sed 's/\\/\\\\/g;s/"/\\"/g')
    _pc="${PLAYLIST_CACHE:-1}"; case "$_pc" in 0|1) ;; *) _pc=1 ;; esac
    _ec="${EPG_CACHE:-1}"; case "$_ec" in 0|1) ;; *) _ec=1 ;; esac
    _auth="0"
    [ -n "${ADMIN_USER:-}" ] && [ -n "${ADMIN_PASS:-}" ] && _auth="1"
    [ -n "${API_TOKEN:-}" ] && _auth="1"
    _ust=$(cat /tmp/iptv-update.status 2>/dev/null || echo "idle")
    case "$_ust" in ok|error|running|idle) ;; *) _ust="idle" ;; esac
    printf '{"status":"ok","server":"%s","playlist":"%s","epg":"%s","uptime":"%s","version":"%s","playlist_url":"%s","playlist_cache":"%s","epg_url":"%s","epg_cache":"%s","auth":"%s","update_state":"%s"}' \
        "$_srv" "$_pl" "$_epg" "$_uptxt" "$CUR_VER" "$_purl" "$_pc" "$_eurl" "$_ec" "$_auth" "$_ust"
    exit 0
fi

# Quick reachability of configured link URLs (no flash write)
if [ "$ACTION" = "check_link" ]; then
    json_hdr
    . "$EC" 2>/dev/null || true
    . "$EXC" 2>/dev/null || true
    _pl_st="skip"; _epg_st="skip"
    if [ "${PLAYLIST_CACHE:-1}" = "0" ] && [ -n "${PLAYLIST_URL:-}" ]; then
        case "$PLAYLIST_URL" in
            http://*|https://*)
                if wget -q --spider --timeout=12 --no-check-certificate "$PLAYLIST_URL" 2>/dev/null; then
                    _pl_st="ok"
                else
                    _pl_st="fail"
                fi
                ;;
            *) _pl_st="fail" ;;
        esac
    fi
    if [ "${EPG_CACHE:-1}" = "0" ] && [ -n "${EPG_URL:-}" ]; then
        case "$EPG_URL" in
            http://*|https://*)
                if wget -q --spider --timeout=12 --no-check-certificate "$EPG_URL" 2>/dev/null; then
                    _epg_st="ok"
                else
                    _epg_st="fail"
                fi
                ;;
            *) _epg_st="fail" ;;
        esac
    fi
    printf '{"status":"ok","playlist":"%s","epg":"%s"}' "$_pl_st" "$_epg_st"
    exit 0
fi

# Playlist/EPG meta for player (link mode) — no auth, LAN-only by design
if [ "$ACTION" = "playlist_meta" ]; then
    json_hdr
    . "$EC" 2>/dev/null || true
    . "$EXC" 2>/dev/null || true
    _purl=$(printf '%s' "${PLAYLIST_URL:-}" | sed 's/\\/\\\\/g;s/"/\\"/g')
    _eurl=$(printf '%s' "${EPG_URL:-}" | sed 's/\\/\\\\/g;s/"/\\"/g')
    _pc="${PLAYLIST_CACHE:-1}"; case "$_pc" in 0|1) ;; *) _pc=1 ;; esac
    _ec="${EPG_CACHE:-1}"; case "$_ec" in 0|1) ;; *) _ec=1 ;; esac
    printf '{"status":"ok","playlist_url":"%s","playlist_cache":"%s","epg_url":"%s","epg_cache":"%s","proxy":"/cgi-bin/playlist_proxy.cgi","epg_proxy":"/cgi-bin/epg_proxy.cgi"}' \
        "$_purl" "$_pc" "$_eurl" "$_ec"
    exit 0
fi

# Stream remote playlist through router (no flash write) — avoids browser CORS
if [ "$ACTION" = "playlist_proxy" ]; then
    . "$EC" 2>/dev/null || true
    case "${PLAYLIST_URL:-}" in
        http://*|https://*)
            printf 'Content-Type: audio/x-mpegurl\r\nCache-Control: no-store\r\n\r\n'
            wget -q --timeout=30 --no-check-certificate -O - "$PLAYLIST_URL" 2>/dev/null || printf '#EXTM3U\n'
            ;;
        *)
            json_hdr
            printf '{"status":"error","message":"No PLAYLIST_URL"}'
            ;;
    esac
    exit 0
fi

if [ "$ACTION" = "epg_proxy" ]; then
    . "$EXC" 2>/dev/null || true
    case "${EPG_URL:-}" in
        http://*|https://*)
            printf 'Content-Type: application/octet-stream\r\nCache-Control: no-store\r\n\r\n'
            wget -q --timeout=45 --header="User-Agent: VLC/3.0" --no-check-certificate -O - "$EPG_URL" 2>/dev/null
            ;;
        *)
            json_hdr
            printf '{"status":"error","message":"No EPG_URL"}'
            ;;
    esac
    exit 0
fi

_ip_whitelist || forbid
_rate_limit || rate_fail
check_auth

if [ -n "$ACTION" ]; then
    check_api_token
    case "$ACTION" in
        backup|import|factory_reset|full_uninstall|auto_update_keep|set_security|set_token|set_whitelist|server_start|server_stop)
            require_protect ;;
    esac
    # backup streams binary — special header handling
    if [ "$ACTION" != "backup" ]; then
        json_hdr
    fi
    case "$ACTION" in
        check_channel)
            URL=$(_urldecode "$(echo "$POST_DATA" | sed -n 's/.*url=\([^&]*\).*/\1/p')")
            URL=$(_sanitize_cgi_url "$URL")
            if ! _validate_cgi_url "$URL"; then
                printf '{"status":"error","message":"Неверный формат URL"}'
            else
                case "$URL" in
                    http*|https*) wget -q --timeout=8 -O - --header="User-Agent: VLC/3.0" "$URL" 2>/dev/null | grep -q "EXTM3U" && printf '{"status":"ok","online":true}' || printf '{"status":"ok","online":false}';;
                    udp*|rtp*) printf '{"status":"ok","online":true}';;
                    *) printf '{"status":"ok","online":false}';;
                esac
            fi ;;

        update_channel)
            . "$EC" 2>/dev/null
            if [ "${PLAYLIST_CACHE:-1}" = "0" ]; then
                printf '{"status":"error","message":"В режиме ссылки каналы не редактируются на роутере"}'
            else
            IDX=$(_sanitize_cgi_idx "$(echo "$POST_DATA" | sed -n 's/.*idx=\([^&]*\).*/\1/p')")
            NURL=$(_sanitize_cgi_url "$(_urldecode "$(echo "$POST_DATA" | sed -n 's/.*new_url=\([^&]*\).*/\1/p')")")
            NGRP=$(_sanitize_cgi_str "$(echo "$POST_DATA" | sed -n 's/.*new_group=\([^&]*\).*/\1/p')")
            if [ -n "$IDX" ] && [ -n "$NURL" ] && _validate_cgi_url "$NURL"; then
                TMP="/tmp/iptv-edit.m3u"; echo "#EXTM3U" > "$TMP"; I=0
                while IFS= read -r L; do
                    case "$L" in
                        "#EXTINF:"*) [ "$I" -eq "$IDX" ] 2>/dev/null && [ -n "$NGRP" ] && L=$(echo "$L" | sed "s/group-title=\"[^\"]*\"/group-title=\"$NGRP\"/"); echo "$L" >> "$TMP" ;;
                        http*|https*|rtsp*|rtmp*|udp*|rtp*) [ "$I" -eq "$IDX" ] 2>/dev/null && echo "$NURL" >> "$TMP" || echo "$L" >> "$TMP"; I=$((I + 1)) ;;
                        *) echo "$L" >> "$TMP" ;;
                    esac
                done < "$PL"
                cp "$TMP" "$PL"
                printf '{"status":"ok","message":"Канал обновлён"}'
            else
                printf '{"status":"error","message":"Неверные данные"}'
            fi
            fi ;;

        refresh_playlist)
            . "$EC" 2>/dev/null
            case "$PLAYLIST_TYPE" in
                url)
                    if [ -z "$PLAYLIST_URL" ] || ! _validate_cgi_url "$PLAYLIST_URL"; then
                        printf '{"status":"error","message":"URL не задан"}'
                    elif [ "${PLAYLIST_CACHE:-1}" = "0" ]; then
                        if wget -q --spider --timeout=10 --no-check-certificate "$PLAYLIST_URL" 2>/dev/null; then
                            printf '{"status":"ok","message":"Ссылка доступна (редирект, без скачивания)","cache":"0"}'
                        else
                            printf '{"status":"error","message":"URL недоступен"}'
                        fi
                    elif wget $(wget_opt) -O "$PL" "$PLAYLIST_URL" 2>/dev/null && [ -s "$PL" ]; then
                        CH=$(grep -c "^#EXTINF" "$PL" 2>/dev/null || true)
                        catchup_enrich_channels_json "$PL" /www/iptv/channels.json 2>/dev/null || true
                        printf '{"status":"ok","message":"Плейлист обновлён! Каналов: %s","cache":"1"}' "$CH"
                    else printf '{"status":"error","message":"Ошибка загрузки"}'; fi ;;
                *) printf '{"status":"error","message":"Невозможно обновить"}' ;;
            esac ;;

        refresh_epg)
            . "$EXC" 2>/dev/null
            if [ -z "$EPG_URL" ] || ! _validate_cgi_url "$EPG_URL"; then
                printf '{"status":"error","message":"EPG URL не задан"}'
            elif [ "${EPG_CACHE:-1}" = "0" ]; then
                if wget -q --spider --timeout=10 --no-check-certificate "$EPG_URL" 2>/dev/null; then
                    printf '{"status":"ok","message":"Ссылка EPG доступна (редирект, без скачивания)","cache":"0"}'
                else
                    printf '{"status":"error","message":"EPG URL недоступен"}'
                fi
            else
                TD="/tmp/epg-dl.tmp"; _ok=false; _trials=0
                while [ "$_trials" -lt 3 ] && [ "$_ok" = "false" ]; do
                    wget -q --timeout=30 --header="User-Agent: VLC/3.0" --no-check-certificate -O "$TD" "$EPG_URL" 2>/dev/null && [ -s "$TD" ] && {
                        M=$(hexdump -n 2 -e '2/1 "%02x"' "$TD" 2>/dev/null)
                        [ "$M" = "1f8b" ] && cp "$TD" "$EGZ" || gzip -c "$TD" > "$EGZ" 2>/dev/null
                        rm -f "$TD"; _ok=true
                    }
                    _trials=$((_trials + 1)); [ "$_ok" = "false" ] && sleep 5
                done
                [ "$_ok" = "true" ] && [ -f "$EGZ" ] && [ -s "$EGZ" ] && {
                    SZ=$(wc -c < "$EGZ"); SZKB=$((SZ / 1024))
                    printf '{"status":"ok","message":"EPG обновлён! gz: %s KB","cache":"1"}' "$SZKB"
                } || printf '{"status":"error","message":"Ошибка EPG"}'
            fi ;;

        set_playlist_url)
            NU=$(_sanitize_cgi_url "$(_urldecode "$(echo "$POST_DATA" | sed -n 's/.*url=\([^&]*\).*/\1/p')")")
            CACHE=$(echo "$POST_DATA" | sed -n 's/.*cache=\([^&]*\).*/\1/p')
            case "$CACHE" in 0) CACHE=0 ;; *) CACHE=1 ;; esac
            if [ -n "$NU" ] && _validate_cgi_url "$NU"; then
                _write_iptv_conf PLAYLIST_TYPE "url" PLAYLIST_URL "$NU" PLAYLIST_SOURCE "" PLAYLIST_CACHE "$CACHE"
                if [ "$CACHE" = "0" ]; then
                    _clear_local_playlist
                    if wget -q --spider --timeout=10 --no-check-certificate "$NU" 2>/dev/null; then
                        printf '{"status":"ok","message":"Ссылка сохранена. /playlist.m3u → редирект (без скачивания)","cache":"0"}'
                    else
                        printf '{"status":"ok","message":"Ссылка сохранена (источник сейчас недоступен)","cache":"0"}'
                    fi
                else
                    wget $(wget_opt) -O "$PL" "$NU" 2>/dev/null && [ -s "$PL" ] && {
                        CH=$(grep -c "^#EXTINF" "$PL" 2>/dev/null || true)
                        catchup_enrich_channels_json "$PL" /www/iptv/channels.json 2>/dev/null || true
                        printf '{"status":"ok","message":"Плейлист загружен! Каналов: %s","cache":"1"}' "$CH"
                    } || printf '{"status":"error","message":"Ошибка загрузки"}'
                fi
            else printf '{"status":"error","message":"Укажите корректный URL"}'; fi ;;

        set_epg_url)
            NU=$(_sanitize_cgi_url "$(_urldecode "$(echo "$POST_DATA" | sed -n 's/.*url=\([^&]*\).*/\1/p')")")
            CACHE=$(echo "$POST_DATA" | sed -n 's/.*cache=\([^&]*\).*/\1/p')
            case "$CACHE" in 0) CACHE=0 ;; *) CACHE=1 ;; esac
            if [ -n "$NU" ] && _validate_cgi_url "$NU"; then
                _write_epg_conf EPG_URL "$NU" EPG_CACHE "$CACHE"
                if [ "$CACHE" = "0" ]; then
                    _clear_local_epg
                    # No scheduled download needed in link mode
                    . "$SC" 2>/dev/null || true
                    printf 'PLAYLIST_INTERVAL="%s"\nEPG_INTERVAL="0"\nPLAYLIST_LAST_UPDATE="%s"\nEPG_LAST_UPDATE="%s"\n' \
                        "${PLAYLIST_INTERVAL:-0}" "${PLAYLIST_LAST_UPDATE:---}" "${EPG_LAST_UPDATE:---}" > "$SC"
                    if wget -q --spider --timeout=10 --no-check-certificate "$NU" 2>/dev/null; then
                        printf '{"status":"ok","message":"Ссылка EPG сохранена. /epg.xml → редирект (без скачивания)","cache":"0"}'
                    else
                        printf '{"status":"ok","message":"Ссылка EPG сохранена (источник сейчас недоступен)","cache":"0"}'
                    fi
                else
                    TD="/tmp/epg-dl.tmp"
                    wget -q --timeout=30 --header="User-Agent: VLC/3.0" --no-check-certificate -O "$TD" "$NU" 2>/dev/null && [ -s "$TD" ] && {
                        M=$(hexdump -n 2 -e '2/1 "%02x"' "$TD" 2>/dev/null)
                        [ "$M" = "1f8b" ] && cp "$TD" "$EGZ" || gzip -c "$TD" > "$EGZ" 2>/dev/null
                        rm -f "$TD"; printf '{"status":"ok","message":"EPG загружен","cache":"1"}'
                    } || { rm -f "$TD"; printf '{"status":"error","message":"Ошибка загрузки EPG"}'; }
                fi
            else printf '{"status":"error","message":"Укажите корректный URL"}'; fi ;;

        set_schedule)
            PI=$(echo "$POST_DATA" | sed -n 's/.*playlist_interval=\([^&]*\).*/\1/p')
            EI=$(echo "$POST_DATA" | sed -n 's/.*epg_interval=\([^&]*\).*/\1/p')
            [ -z "$PI" ] && PI=0; [ -z "$EI" ] && EI=0
            _is_interval "$PI" || PI=0
            _is_interval "$EI" || EI=0
            . "$SC" 2>/dev/null
            printf 'PLAYLIST_INTERVAL="%s"\nEPG_INTERVAL="%s"\nPLAYLIST_LAST_UPDATE="%s"\nEPG_LAST_UPDATE="%s"\n' \
                "$PI" "$EI" "${PLAYLIST_LAST_UPDATE:---}" "${EPG_LAST_UPDATE:---}" > "$SC"
            printf '{"status":"ok","message":"Расписание сохранено"}' ;;

        set_playlist_name)
            NM=$(_sanitize_cgi_str "$(echo "$POST_DATA" | sed -n 's/.*name=\([^&]*\).*/\1/p')")
            if [ -n "$NM" ]; then
                _write_iptv_conf PLAYLIST_NAME "$NM"
                printf '{"status":"ok","message":"Название сохранено"}'
            else printf '{"status":"error","message":"Укажите название"}'; fi ;;

        get_epg)
            . "$EXC" 2>/dev/null
            if [ "${EPG_CACHE:-1}" = "0" ]; then
                printf '{"status":"ok","rows":[],"cache":"0","message":"Режим ссылки: EPG у источника"}'
            elif [ -f "$EGZ" ]; then
                now_ts=$(date '+%Y%m%d%H%M%S' 2>/dev/null)
                rows=$(gunzip -c "$EGZ" 2>/dev/null | awk -v now="$now_ts" 'BEGIN{printf "[";f=1;c=0}/<programme /{s=$0;st="";ch="";if(match(s,/start="[0-9]+/))st=substr(s,RSTART+7,RLENGTH-7);if(match(s,/channel="[^"]+"/))ch=substr(s,RSTART+9,RLENGTH-9)}/<title/{t=$0;if(match(t,/<title[^>]*>[^<]*<\/title>/)){t=substr(t,RSTART,RLENGTH);gsub(/<[^>]*>/,"",t);ti=t}}/<\/programme>/{if(ti!=""&&ch!=""&&st!=""){if(!f)printf ",";f=0;gsub(/"/,"\\\"",ti);gsub(/"/,"\\\"",ch);printf "{\"t\":\"%s:%s\",\"c\":\"%s\",\"p\":\"%s\"}",substr(st,9,2),substr(st,11,2),ch,ti;c++;if(c>=50)exit}ti=""}END{printf "]"}' 2>/dev/null)
                printf '{"status":"ok","rows":%s,"cache":"1"}' "$rows"
            else printf '{"status":"ok","rows":[],"cache":"1"}'; fi ;;

        toggle_favorite)
            IDX=$(_sanitize_cgi_idx "$(echo "$POST_DATA" | sed -n 's/.*idx=\([^&]*\).*/\1/p')")
            [ -f "$FAV" ] || echo "[]" > "$FAV"
            if grep -q "\"$IDX\"" "$FAV" 2>/dev/null; then
                awk -v idx="$IDX" 'BEGIN{RS=",";ORS=""}{gsub(/[\[\]]/,"");gsub(/"/,"");if($0!=idx)print (NR>1?",":"")$0}' "$FAV" > /tmp/fav_tmp.json
                printf '[%s]' "$(cat /tmp/fav_tmp.json)" > "$FAV"
                printf '{"status":"ok","fav":false}'
            else
                if [ "$(cat "$FAV")" = "[]" ]; then printf '["%s"]' "$IDX" > "$FAV"
                else sed -i "s/\]/,\"$IDX\"\]/" "$FAV"; fi
                printf '{"status":"ok","fav":true}'
            fi ;;

        get_favorites)
            [ -f "$FAV" ] || echo "[]" > "$FAV"
            printf '{"status":"ok","favorites":%s}' "$(cat "$FAV")" ;;

        set_security)
            U=$(_sanitize_cgi_str "$(echo "$POST_DATA" | sed -n 's/.*user=\([^&]*\).*/\1/p')")
            P=$(_sanitize_cgi_str "$(echo "$POST_DATA" | sed -n 's/.*pass=\([^&]*\).*/\1/p')")
            cur_token=$(grep '^API_TOKEN=' "$SEC" 2>/dev/null | sed 's/^API_TOKEN="//;s/"$//' || true)
            if [ -n "$U" ] && [ -n "$P" ]; then
                printf 'ADMIN_USER="%s"\nADMIN_PASS="%s"\nAPI_TOKEN="%s"\n' "$(_cfg_escape "$U")" "$(_cfg_escape "$P")" "$(_cfg_escape "$cur_token")" > "$SEC"
                printf '{"status":"ok","message":"Пароль установлен"}'
            else
                printf 'ADMIN_USER=""\nADMIN_PASS=""\nAPI_TOKEN="%s"\n' "$(_cfg_escape "$cur_token")" > "$SEC"
                printf '{"status":"ok","message":"Авторизация отключена"}'
            fi
            chmod 600 "$SEC" 2>/dev/null ;;

        set_token)
            T=$(_sanitize_cgi_str "$(echo "$POST_DATA" | sed -n 's/.*token=\([^&]*\).*/\1/p')")
            cur_user=$(grep '^ADMIN_USER=' "$SEC" 2>/dev/null | sed 's/^ADMIN_USER="//;s/"$//' || true)
            cur_pass=$(grep '^ADMIN_PASS=' "$SEC" 2>/dev/null | sed 's/^ADMIN_PASS="//;s/"$//' || true)
            printf 'ADMIN_USER="%s"\nADMIN_PASS="%s"\nAPI_TOKEN="%s"\n' "$(_cfg_escape "$cur_user")" "$(_cfg_escape "$cur_pass")" "$(_cfg_escape "$T")" > "$SEC"
            chmod 600 "$SEC" 2>/dev/null
            printf '{"status":"ok","message":"Токен сохранён"}' ;;

        check_update)
            CUR="$CUR_VER"
            [ -f "$HOME/lib/core.sh" ] && \
                CUR=$(grep -o 'IPTV_MANAGER_VERSION="[^"]*"' "$HOME/lib/core.sh" 2>/dev/null | head -1 | sed 's/IPTV_MANAGER_VERSION="//;s/"//')
            [ -z "$CUR" ] && CUR="$CUR_VER"
            LATEST=$(wget -q --timeout=10 --no-check-certificate -O - "$PKG_RAW/lib/core.sh" 2>/dev/null \
                | grep -o 'IPTV_MANAGER_VERSION="[^"]*"' | head -1 | sed 's/IPTV_MANAGER_VERSION="//;s/"//')
            if [ -z "$LATEST" ]; then
                printf '{"status":"error","message":"Не удалось связаться с GitHub","current":"%s","latest":""}' "$CUR"
            else
                [ "$LATEST" != "$CUR" ] && _upd=true || _upd=false
                printf '{"status":"ok","update":%s,"current":"%s","latest":"%s"}' "$_upd" "$CUR" "$LATEST"
            fi ;;

        system_info)
            _up=$(cat /proc/uptime 2>/dev/null | cut -d. -f1)
            _d=$((_up / 86400)); _h=$(((_up % 86400) / 3600)); _m=$(((_up % 3600) / 60))
            _uptxt=""; [ "$_d" -gt 0 ] && _uptxt="${_d}д "; _uptxt="${_uptxt}${_h}ч ${_m}м"
            _mem_total=$(awk '/MemTotal/{printf "%d",$2/1024}' /proc/meminfo 2>/dev/null)
            _mem_free=$(awk '/MemAvailable/{printf "%d",$2/1024}' /proc/meminfo 2>/dev/null)
            [ -z "$_mem_free" ] && _mem_free=$(awk '/MemFree/{printf "%d",$2/1024}' /proc/meminfo 2>/dev/null)
            _mem_used=$((_mem_total - _mem_free))
            _disk_total=$(df / 2>/dev/null | awk 'NR==2{print $2}')
            _disk_used=$(df / 2>/dev/null | awk 'NR==2{print $3}')
            _disk_pct=$(df / 2>/dev/null | awk 'NR==2{print $5}')
            printf '{"status":"ok","uptime":"%s","mem_total":"%sMB","mem_used":"%sMB","disk_total":"%s","disk_used":"%s","disk_pct":"%s"}' "$_uptxt" "$_mem_total" "$_mem_used" "$_disk_total" "$_disk_used" "$_disk_pct"
            ;;

        server_start)
            printf '{"status":"ok"}'
            ( sleep 1; /etc/init.d/iptv-manager restart >/dev/null 2>&1 || /etc/init.d/iptv-manager start >/dev/null 2>&1 ) & ;;
        server_stop)
            printf '{"status":"ok"}'
            ( sleep 1; /etc/init.d/iptv-manager stop >/dev/null 2>&1 ) & ;;
        server_status)
            if /etc/init.d/iptv-manager status 2>/dev/null | grep -q running; then
                printf '{"status":"ok","output":"running"}'
            elif [ -f /var/run/iptv-httpd.pid ] && kill -0 "$(cat /var/run/iptv-httpd.pid 2>/dev/null)" 2>/dev/null; then
                printf '{"status":"ok","output":"running"}'
            else printf '{"status":"ok","output":"stopped"}'; fi ;;

        backup)
            BF="/tmp/iptv-backup-$(date +%Y%m%d%H%M%S).tar.gz"
            tar czf "$BF" -C /etc iptv 2>/dev/null
            if [ -f "$BF" ]; then
                SZ=$(wc -c < "$BF")
                printf 'Content-Type: application/gzip\r\nContent-Disposition: attachment; filename="iptv-backup.tar.gz"\r\nContent-Length: %s\r\n\r\n' "$SZ"
                cat "$BF"; rm -f "$BF"
            else json_hdr; printf '{"status":"error","message":"Ошибка бэкапа"}'; fi ;;

        import)
            TF="/tmp/iptv-restore.tar.gz"
            # Prefer raw upload (?action=import); fallback form body
            if [ ! -s "$TF" ] && [ "$CL" -gt 0 ] 2>/dev/null && [ -n "$POST_DATA" ]; then
                printf '%s' "$POST_DATA" > "$TF"
            fi
            if [ -s "$TF" ]; then
                mkdir -p /tmp/iptv-restore-$$
                if tar xzf "$TF" -C /tmp/iptv-restore-$$ 2>/dev/null; then
                    # Only restore files under iptv/
                    if [ -d /tmp/iptv-restore-$$/iptv ]; then
                        mkdir -p /etc/iptv
                        for f in iptv.conf epg.conf schedule.conf security.conf favorites.json provider.conf playlist.m3u telegram.conf ip_whitelist.txt defaults.conf; do
                            [ -f "/tmp/iptv-restore-$$/iptv/$f" ] && cp "/tmp/iptv-restore-$$/iptv/$f" "/etc/iptv/$f"
                        done
                        chmod 600 /etc/iptv/security.conf /etc/iptv/telegram.conf 2>/dev/null || true
                        . /etc/iptv/iptv.conf 2>/dev/null || true
                        if [ "${PLAYLIST_CACHE:-1}" != "0" ] && [ -f /etc/iptv/playlist.m3u ]; then
                            catchup_enrich_channels_json /etc/iptv/playlist.m3u /www/iptv/channels.json 2>/dev/null || true
                        fi
                        printf '{"status":"ok","message":"Бэкап восстановлен"}'
                    else
                        printf '{"status":"error","message":"В архиве нет iptv/"}'
                    fi
                else printf '{"status":"error","message":"Ошибка восстановления"}'; fi
                rm -rf /tmp/iptv-restore-$$ "$TF"
            else printf '{"status":"error","message":"Нет данных"}'; fi ;;

        validate_playlist)
            VU=$(_sanitize_cgi_url "$(_urldecode "$(echo "$POST_DATA" | sed -n 's/.*url=\([^&]*\).*/\1/p')")")
            if [ -n "$VU" ] && _validate_cgi_url "$VU"; then
                if wget -q --spider --timeout=10 --no-check-certificate "$VU" 2>/dev/null; then
                    VCH=$(wget -q --timeout=10 --no-check-certificate -O - "$VU" 2>/dev/null | grep -c "^#EXTINF" || true)
                    printf '{"status":"ok","valid":true,"channels":"%s"}' "$VCH"
                else printf '{"status":"ok","valid":false}'; fi
            else printf '{"status":"error","message":"Укажите URL"}'; fi ;;

        merge_playlists)
            MP=$(_urldecode "$(echo "$POST_DATA" | sed -n 's/.*urls=\([^&]*\).*/\1/p')")
            echo "#EXTM3U" > /tmp/iptv-merged.m3u
            for _u in $MP; do
                _u=$(_sanitize_cgi_url "$_u")
                _validate_cgi_url "$_u" || continue
                wget -q --timeout=15 --no-check-certificate -O /tmp/_ipl.m3u "$_u" 2>/dev/null && grep "^#\|^http" /tmp/_ipl.m3u >> /tmp/iptv-merged.m3u 2>/dev/null
            done
            _mc=$(grep -c "^#EXTINF" /tmp/iptv-merged.m3u 2>/dev/null || true)
            cp /tmp/iptv-merged.m3u "$PL" 2>/dev/null
            _write_iptv_conf PLAYLIST_TYPE "url" PLAYLIST_CACHE "1" PLAYLIST_SOURCE ""
            catchup_enrich_channels_json "$PL" /www/iptv/channels.json 2>/dev/null || true
            printf '{"status":"ok","merged_channels":"%s","cache":"1"}' "${_mc:-0}" ;;

        set_whitelist)
            WLIPS=$(_urldecode "$(echo "$POST_DATA" | sed -n 's/.*ips=\([^&]*\).*/\1/p')")
            if [ -n "$WLIPS" ]; then
                echo "$WLIPS" | tr ' ,' '\n' | tr -cd '0-9a-fA-F:.\n' | grep -v '^$' > "$WL"
            else : > "$WL"; fi
            printf '{"status":"ok","message":"Список IP обновлён"}' ;;

        get_whitelist)
            [ -f "$WL" ] || : > "$WL"
            ips=$(tr '\n' ' ' < "$WL" | sed 's/ *$//')
            printf '{"status":"ok","ips":"%s"}' "$ips" ;;

        telegram_test)
            if [ -f "$HOME/lib/telegram.sh" ] && [ -f "$HOME/lib/core.sh" ]; then
                . "$HOME/lib/core.sh" 2>/dev/null
                . "$HOME/lib/logger.sh" 2>/dev/null
                . "$HOME/lib/telegram.sh" 2>/dev/null
                if telegram_send "IPTV Manager: test OK"; then
                    printf '{"status":"ok","message":"Сообщение отправлено"}'
                else
                    printf '{"status":"error","message":"Не удалось отправить (проверьте токен/chat_id)"}'
                fi
            else
                printf '{"status":"error","message":"Telegram module missing"}'
            fi ;;

        set_telegram)
            BT=$(_sanitize_cgi_str "$(echo "$POST_DATA" | sed -n 's/.*bot_token=\([^&]*\).*/\1/p')")
            CI=$(_sanitize_cgi_str "$(echo "$POST_DATA" | sed -n 's/.*chat_id=\([^&]*\).*/\1/p')")
            EN=$(echo "$POST_DATA" | sed -n 's/.*enabled=\([^&]*\).*/\1/p')
            case "$EN" in 1|true|yes|on) EN=1;; *) EN=0;; esac
            mkdir -p /etc/iptv
            printf 'TELEGRAM_ENABLED="%s"\nTELEGRAM_BOT_TOKEN="%s"\nTELEGRAM_CHAT_ID="%s"\n' \
                "$EN" "$(_cfg_escape "$BT")" "$(_cfg_escape "$CI")" > /etc/iptv/telegram.conf
            chmod 600 /etc/iptv/telegram.conf 2>/dev/null
            printf '{"status":"ok","message":"Telegram сохранён"}' ;;

        get_catchup_url)
            catchup_get_url "$POST_DATA" 2>/dev/null || printf '{"status":"error","message":"Catchup not available"}' ;;

        auto_update_keep)
            printf '{"status":"ok","message":"Обновление запущено. Подождите 20–40 секунд."}'
            ( sleep 1
              LOG=/tmp/iptv-update.log
              ST=/tmp/iptv-update.status
              echo "running" > "$ST"
              _tg_fail() {
                if [ -f "$HOME/lib/core.sh" ] && [ -f "$HOME/lib/telegram.sh" ]; then
                  . "$HOME/lib/core.sh" 2>/dev/null
                  . "$HOME/lib/telegram.sh" 2>/dev/null
                  telegram_update_failed "$1" 2>/dev/null || true
                fi
              }
              {
                echo "=== IPTV update $(date) ==="
                if ! wget -q --timeout=30 --no-check-certificate -O /tmp/iptv-install.sh \
                    "https://raw.githubusercontent.com/$GITHUB_REPO/$GITHUB_BRANCH/install.sh"; then
                  echo "ERROR: download install.sh failed"
                  echo "error" > "$ST"
                  _tg_fail "download install.sh failed"
                  exit 1
                fi
                if sh /tmp/iptv-install.sh --non-interactive --update; then
                  [ -f /usr/share/iptv-manager/generate-assets.sh ] && \
                    sh /usr/share/iptv-manager/generate-assets.sh || true
                  # Mark done BEFORE restart — restart kills this shell
                  echo "OK"
                  echo "ok" > "$ST"
                  /etc/init.d/iptv-manager restart 2>/dev/null || true
                else
                  echo "ERROR: install.sh failed"
                  echo "error" > "$ST"
                  _tg_fail "install.sh failed"
                fi
              } >"$LOG" 2>&1
            ) </dev/null >/dev/null 2>&1 &
            sleep 1; exit 0 ;;

        update_status)
            ST=$(cat /tmp/iptv-update.status 2>/dev/null || echo "idle")
            TAIL=$(tail -n 5 /tmp/iptv-update.log 2>/dev/null | tr '\n' '|' | sed 's/"/\\"/g')
            printf '{"status":"ok","state":"%s","log":"%s"}' "$ST" "${TAIL:-}" ;;

        factory_reset)
            printf '{"status":"ok","message":"Сброс запущен. Подождите 20–40 секунд."}'
            ( sleep 2
              LOG=/tmp/iptv-update.log
              ST=/tmp/iptv-update.status
              echo "running" > "$ST"
              {
                echo "=== IPTV factory_reset $(date) ==="
                /etc/init.d/iptv-manager stop 2>/dev/null
                rm -f /etc/iptv/iptv.conf /etc/iptv/epg.conf /etc/iptv/schedule.conf \
                      /etc/iptv/security.conf /etc/iptv/favorites.json /etc/iptv/provider.conf \
                      /etc/iptv/playlist.m3u /etc/iptv/telegram.conf
                if ! wget -q --timeout=30 --no-check-certificate -O /tmp/iptv-install.sh \
                    "https://raw.githubusercontent.com/$GITHUB_REPO/$GITHUB_BRANCH/install.sh"; then
                  echo "ERROR: download install.sh failed"
                  echo "error" > "$ST"
                  exit 1
                fi
                sh /tmp/iptv-install.sh --non-interactive --update
                [ -f /usr/share/iptv-manager/generate-assets.sh ] && \
                  sh /usr/share/iptv-manager/generate-assets.sh || true
                echo "ok" > "$ST"
                /etc/init.d/iptv-manager start 2>/dev/null
              } >"$LOG" 2>&1
            ) </dev/null >/dev/null 2>&1 &
            sleep 1; exit 0 ;;

        full_uninstall)
            printf '{"status":"ok","message":"Полное удаление запущено. Через несколько секунд сервис исчезнет."}'
            ( sleep 2
              LOG=/tmp/iptv-uninstall.log
              {
                echo "=== IPTV full_uninstall $(date) ==="
                /etc/init.d/iptv-manager stop 2>/dev/null || true
                kill "$(pgrep -f 'uhttpd.*8082')" 2>/dev/null || true
                kill "$(pgrep -f 'iptv-scheduler')" 2>/dev/null || true
                kill "$(pgrep -f 'iptv-watchdog')" 2>/dev/null || true
                kill "$(pgrep -f 'scheduler-daemon')" 2>/dev/null || true
                sleep 1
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
                rm -f /usr/bin/iptv-watchdog.sh /usr/bin/iptv
                sed -i '/iptv-watchdog/d;/iptv-manager/d;/iptv-scheduler/d' /etc/rc.local 2>/dev/null || true
                rm -f /var/run/iptv-httpd.pid /var/run/iptv-scheduler.pid
                rm -rf /tmp/iptv-restore-* 2>/dev/null || true
                rm -f /tmp/iptv-* /tmp/epg-dl.tmp /tmp/rf_tmp /tmp/iptv-epg.xml /tmp/iptv-epg.xml.gz /tmp/iptv-blocked-* 2>/dev/null || true
                rm -f /usr/lib/opkg/info/luci-app-iptv-manager.* 2>/dev/null || true
                rm -rf /tmp/luci-modulecache /tmp/luci-indexcache* /tmp/luci-*cache* 2>/dev/null || true
                uci -q delete iptv 2>/dev/null || true
                uci -q commit iptv 2>/dev/null || true
                /etc/init.d/rpcd restart 2>/dev/null || true
                echo "OK: purged"
              } >"$LOG" 2>&1
            ) </dev/null >/dev/null 2>&1 &
            sleep 1; exit 0 ;;

        *) printf '{"status":"error","message":"Unknown action"}' ;;
    esac
    exit 0
fi

# Serve admin.html
hdr
if [ -f /www/iptv/admin.html ]; then
    . /etc/iptv/iptv.conf 2>/dev/null || true
    . /etc/iptv/epg.conf 2>/dev/null || true
    . /etc/iptv/schedule.conf 2>/dev/null || true
    _pi="${PLAYLIST_INTERVAL:-0}"
    _ei="${EPG_INTERVAL:-0}"
    _plu="${PLAYLIST_LAST_UPDATE:----}"
    _elu="${EPG_LAST_UPDATE:----}"
    _pname=$(printf '%s' "${PLAYLIST_NAME:-}" | sed 's/[&|\\]/g')
    _purl=$(printf '%s' "${PLAYLIST_URL:-}" | sed 's/[&|\\]/g')
    _eurl=$(printf '%s' "${EPG_URL:-}" | sed 's/[&|\\]/g')
    _pcache="${PLAYLIST_CACHE:-1}"
    case "$_pcache" in 0|1) ;; *) _pcache=1 ;; esac
    _ecache="${EPG_CACHE:-1}"
    case "$_ecache" in 0|1) ;; *) _ecache=1 ;; esac
    _ver="$CUR_VER"
    sed -e "s|__PI__|$_pi|g" \
        -e "s|__EI__|$_ei|g" \
        -e "s|__PLU__|$_plu|g" \
        -e "s|__ELU__|$_elu|g" \
        -e "s|__PNAME__|$_pname|g" \
        -e "s|__PURL__|$_purl|g" \
        -e "s|__EURL__|$_eurl|g" \
        -e "s|__PCACHE__|$_pcache|g" \
        -e "s|__ECACHE__|$_ecache|g" \
        -e "s|__VER__|$_ver|g" \
        /www/iptv/admin.html
else
    echo "<h1>IPTV Manager</h1><p>admin.html not found.</p>"
fi
ADMINCGI

    chmod +x "$output" || log_error "Failed to chmod admin.cgi"
    log_info "Admin CGI generated: $output"
}

cgi_generate_playlist() {
    local output="${1:-/www/iptv/cgi-bin/playlist.cgi}"
    mkdir -p "$(dirname "$output")" || return 1

    cat > "$output" << 'PLCGI'
#!/bin/sh
# Serve /playlist.m3u — redirect (link mode) or local file (cache mode)
EC="/etc/iptv/iptv.conf"
PL="/etc/iptv/playlist.m3u"
PLAYLIST_CACHE="1"
PLAYLIST_URL=""
[ -f "$EC" ] && . "$EC" 2>/dev/null

_valid_url() {
    case "$1" in
        http://*|https://*) return 0 ;;
        *) return 1 ;;
    esac
}

if [ "${PLAYLIST_CACHE:-1}" = "0" ] && [ -n "$PLAYLIST_URL" ] && _valid_url "$PLAYLIST_URL"; then
    printf 'Status: 302 Found\r\nLocation: %s\r\nCache-Control: no-store\r\nContent-Type: text/plain\r\nContent-Length: 0\r\n\r\n' "$PLAYLIST_URL"
    exit 0
fi

printf 'Content-Type: audio/x-mpegurl\r\nCache-Control: no-cache\r\n\r\n'
if [ -f "$PL" ] && [ -s "$PL" ]; then
    cat "$PL"
else
    printf '#EXTM3U\n'
fi
PLCGI
    chmod +x "$output"

    # Same-origin proxy for browser player (link mode, no flash write)
    cat > "$(dirname "$output")/playlist_proxy.cgi" << 'PXY'
#!/bin/sh
EC="/etc/iptv/iptv.conf"
PLAYLIST_URL=""
[ -f "$EC" ] && . "$EC" 2>/dev/null
case "${PLAYLIST_URL:-}" in
    http://*|https://*)
        printf 'Content-Type: audio/x-mpegurl\r\nCache-Control: no-store\r\n\r\n'
        wget -q --timeout=30 --no-check-certificate -O - "$PLAYLIST_URL" 2>/dev/null || printf '#EXTM3U\n'
        ;;
    *)
        printf 'Content-Type: audio/x-mpegurl\r\n\r\n#EXTM3U\n'
        ;;
esac
PXY
    chmod +x "$(dirname "$output")/playlist_proxy.cgi"

    cat > "$(dirname "$output")/epg_proxy.cgi" << 'EPXY'
#!/bin/sh
EXC="/etc/iptv/epg.conf"
EPG_URL=""
[ -f "$EXC" ] && . "$EXC" 2>/dev/null
case "${EPG_URL:-}" in
    http://*|https://*)
        printf 'Content-Type: application/octet-stream\r\nCache-Control: no-store\r\n\r\n'
        wget -q --timeout=45 --header="User-Agent: VLC/3.0" --no-check-certificate -O - "$EPG_URL" 2>/dev/null
        ;;
    *)
        printf 'Content-Type: text/xml\r\n\r\n<?xml version="1.0"?><tv></tv>'
        ;;
esac
EPXY
    chmod +x "$(dirname "$output")/epg_proxy.cgi"
}

cgi_generate_epg() {
    local output="${1:-/www/iptv/cgi-bin/epg.cgi}"
    mkdir -p "$(dirname "$output")" || return 1

    cat > "$output" << 'EPGCGI'
#!/bin/sh
# Serve /epg.xml — redirect (link mode) or local gzip in /tmp
EXC="/etc/iptv/epg.conf"
EGZ="/tmp/iptv-epg.xml.gz"
EPG_CACHE="1"
EPG_URL=""
[ -f "$EXC" ] && . "$EXC" 2>/dev/null

_valid_url() {
    case "$1" in
        http://*|https://*) return 0 ;;
        *) return 1 ;;
    esac
}

if [ "${EPG_CACHE:-1}" = "0" ] && [ -n "$EPG_URL" ] && _valid_url "$EPG_URL"; then
    printf 'Status: 302 Found\r\nLocation: %s\r\nCache-Control: no-store\r\nContent-Type: text/plain\r\nContent-Length: 0\r\n\r\n' "$EPG_URL"
    exit 0
fi

if [ -f "$EGZ" ] && [ -s "$EGZ" ]; then
    printf 'Content-Type: text/xml; charset=utf-8\r\nCache-Control: no-cache\r\n\r\n'
    gunzip -c "$EGZ" 2>/dev/null
else
    printf 'Content-Type: text/xml\r\n\r\n<?xml version="1.0"?><tv></tv>'
fi
EPGCGI
    chmod +x "$output"
}
