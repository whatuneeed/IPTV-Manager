#!/bin/sh
# ==========================================
# IPTV Manager — Scheduler module
# Автоматическое обновление плейлиста и EPG
# ==========================================

_date_to_epoch() {
    local input="$1"
    local day month year hour min
    day=$(echo "$input" | cut -d. -f1)
    month=$(echo "$input" | cut -d. -f2)
    year=$(echo "$input" | cut -d. -f3 | cut -d' ' -f1)
    hour=$(echo "$input" | cut -d' ' -f2 | cut -d: -f1)
    min=$(echo "$input" | cut -d: -f2)
    case "$year" in ''|*[!0-9]*) echo "0"; return;; esac
    case "$month" in ''|*[!0-9]*) echo "0"; return;; esac
    awk -v y="$year" -v m="$month" -v d="${day:-1}" -v h="${hour:-0}" -v mi="${min:-0}" 'BEGIN{
        days = 0
        for(i=1970; i<y; i++) days += (i%4==0) ? 366 : 365
        split("31,28,31,30,31,30,31,31,30,31,30,31", md, ",")
        if(y%4==0) md[2]=29
        for(i=1; i<m; i++) days += md[i]
        days += d - 1
        printf "%d", days*86400 + h*3600 + mi*60
    }'
}

# One tick: refresh playlist/EPG if due
scheduler_tick() {
    load_sched
    local N L NT
    N=$(date +%s 2>/dev/null || echo 0)

    if [ "${PLAYLIST_INTERVAL:-0}" -gt 0 ] 2>/dev/null; then
        load_config 2>/dev/null || true
        L=$(_date_to_epoch "${PLAYLIST_LAST_UPDATE:-0}")
        if [ "$(( (N-L)/3600 ))" -ge "$PLAYLIST_INTERVAL" ] 2>/dev/null; then
            # Link mode: no download; optional URL reachability for Telegram
            if [ "${PLAYLIST_CACHE:-1}" = "0" ]; then
                if [ -n "${PLAYLIST_URL:-}" ]; then
                    case "$PLAYLIST_URL" in
                        http://*|https://*)
                            if wget -q --spider --timeout=15 --no-check-certificate "$PLAYLIST_URL" 2>/dev/null; then
                                telegram_link_ok 2>/dev/null || true
                            else
                                telegram_link_unreachable "$PLAYLIST_URL" 2>/dev/null || true
                            fi
                            ;;
                    esac
                fi
            else
                if type playlist_refresh >/dev/null 2>&1; then
                    playlist_refresh 2>/dev/null || true
                fi
            fi
            NT=$(date '+%d.%m.%Y %H:%M')
            save_sched "$PLAYLIST_INTERVAL" "$EPG_INTERVAL" "$NT" "$EPG_LAST_UPDATE"
            load_sched
        fi
    fi

    if [ "${EPG_INTERVAL:-0}" -gt 0 ] 2>/dev/null; then
        load_epg 2>/dev/null || true
        # Link mode: never pull EPG onto the router
        if [ "${EPG_CACHE:-1}" = "0" ]; then
            :
        else
            L=$(_date_to_epoch "${EPG_LAST_UPDATE:-0}")
            if [ "$(( (N-L)/3600 ))" -ge "$EPG_INTERVAL" ] 2>/dev/null; then
                if type epg_refresh >/dev/null 2>&1; then
                    if ! epg_refresh 2>/dev/null; then
                        telegram_epg_error 2>/dev/null || true
                    fi
                fi
                NT=$(date '+%d.%m.%Y %H:%M')
                save_sched "$PLAYLIST_INTERVAL" "$EPG_INTERVAL" "$PLAYLIST_LAST_UPDATE" "$NT"
            fi
        fi
    fi
}

# Foreground loop for procd
scheduler_run_loop() {
    echo $$ > /var/run/iptv-scheduler.pid
    while true; do
        sleep 60
        scheduler_tick
    done
}

# Start via procd (preferred) or background fallback
scheduler_start() {
    if [ -x /etc/init.d/iptv-manager ]; then
        /etc/init.d/iptv-manager reload 2>/dev/null || true
        # Ensure service running so scheduler instance exists
        /etc/init.d/iptv-manager start 2>/dev/null || true
        log_info "Scheduler managed by procd"
        echo_success "Планировщик активен (procd)"
        return 0
    fi

    scheduler_stop
    (
        . "${IPTV_MANAGER_HOME:-/usr/share/iptv-manager}/lib/scheduler.sh"
        scheduler_run_loop
    ) >/dev/null 2>&1 &
    log_info "Scheduler started (fallback)"
    echo_success "Планировщик запущен"
}

scheduler_stop() {
    kill "$(cat /var/run/iptv-scheduler.pid 2>/dev/null)" 2>/dev/null || true
    rm -f /var/run/iptv-scheduler.pid /tmp/iptv-scheduler.sh
    log_info "Scheduler stopped"
}
