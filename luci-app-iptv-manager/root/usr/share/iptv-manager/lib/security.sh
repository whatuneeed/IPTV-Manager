#!/bin/sh
# ==========================================
# IPTV Manager — Security module
# Rate limiting, IP whitelist, авторизация
# ==========================================

# --- Rate limiter (per-IP) ---
_rate_limit() {
    local ip="${REMOTE_ADDR:-unknown}"
    ip=$(echo "$ip" | tr -cd '0-9a-fA-F:.' )
    [ -z "$ip" ] && ip="unknown"
    local now
    now=$(date +%s)
    local block_file="/tmp/iptv-blocked-$ip"
    local rate_file="/var/run/iptv-ratelimit-$ip"
    local limit="${RATE_LIMIT:-60}"
    local block_dur="${BLOCK_DURATION:-300}"

    if [ -f "$block_file" ] && [ "$(cat "$block_file")" -gt "$now" ] 2>/dev/null; then
        return 1
    fi

    mkdir -p /var/run 2>/dev/null || true
    [ -f "$rate_file" ] || : > "$rate_file"

    local recent
    recent=$(awk -v n="$now" 'BEGIN{c=0}{if($1>n-60)c++}END{print c+0}' "$rate_file" 2>/dev/null)
    echo "$now" >> "$rate_file"

    local tmp_rf="/tmp/rf_tmp.$$"
    awk -v n="$now" '{if($1>n-60)print}' "$rate_file" > "$tmp_rf" 2>/dev/null && mv "$tmp_rf" "$rate_file"

    if _is_number "$recent" && [ "$recent" -ge "$limit" ] 2>/dev/null; then
        echo "$((now + block_dur))" > "$block_file"
        log_warn "Rate limit exceeded for $ip ($recent requests/min)" 2>/dev/null || true
        return 1
    fi
    return 0
}

# --- IP whitelist ---
_ip_whitelist() {
    local wl="${WHITELIST_FILE:-/etc/iptv/ip_whitelist.txt}"
    [ -s "$wl" ] || return 0
    local ip="${REMOTE_ADDR%:*}"
    ip=$(echo "$ip" | tr -cd '0-9a-fA-F:.' )
    grep -qx "$ip" "$wl" 2>/dev/null || return 1
}

# Validate IPv4-ish / simple tokens for whitelist lines
_sanitize_ip_list() {
    echo "$1" | tr ' ,' '\n' | while IFS= read -r line; do
        line=$(echo "$line" | tr -cd '0-9a-fA-F:.' )
        [ -n "$line" ] && echo "$line"
    done
}

# --- Security config ---
security_set_password() {
    local user="$1"
    local pass="$2"
    local cur_token
    cur_token=$(grep '^API_TOKEN=' "$SECURITY_FILE" 2>/dev/null | sed 's/^API_TOKEN="//;s/"$//' || true)
    user=$(_cfg_safe_token "$user")
    pass=$(_cfg_safe_token "$pass")

    if [ -z "$user" ]; then
        _cfg_write_kv "$SECURITY_FILE" ADMIN_USER "" ADMIN_PASS "" API_TOKEN "$cur_token"
        log_info "Password authentication disabled"
    else
        _cfg_write_kv "$SECURITY_FILE" ADMIN_USER "$user" ADMIN_PASS "$pass" API_TOKEN "$cur_token"
        log_info "Password authentication enabled for user: $user"
    fi
    chmod 600 "$SECURITY_FILE" 2>/dev/null || true
}

security_set_token() {
    local token
    token=$(_cfg_safe_token "$1")
    local cur_user cur_pass
    cur_user=$(grep '^ADMIN_USER=' "$SECURITY_FILE" 2>/dev/null | sed 's/^ADMIN_USER="//;s/"$//' || true)
    cur_pass=$(grep '^ADMIN_PASS=' "$SECURITY_FILE" 2>/dev/null | sed 's/^ADMIN_PASS="//;s/"$//' || true)
    _cfg_write_kv "$SECURITY_FILE" ADMIN_USER "$cur_user" ADMIN_PASS "$cur_pass" API_TOKEN "$token"
    chmod 600 "$SECURITY_FILE" 2>/dev/null || true
    log_info "API token ${token:+enabled}${token:-disabled}"
}

security_set_whitelist() {
    local ips="$1"
    if [ -n "$ips" ]; then
        _sanitize_ip_list "$ips" > "$WHITELIST_FILE"
        log_info "IP whitelist updated"
    else
        : > "$WHITELIST_FILE"
        log_info "IP whitelist cleared (all allowed)"
    fi
}
