#!/bin/sh
# Unit tests: safe config writers + interval validation

logger() { true; }

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$SCRIPT_DIR/../luci-app-iptv-manager/root/usr/share/iptv-manager/lib/core.sh"

IPTV_DIR="/tmp/test-iptv-sec"
CONFIG_FILE="$IPTV_DIR/iptv.conf"
SCHEDULE_FILE="$IPTV_DIR/schedule.conf"
SECURITY_FILE="$IPTV_DIR/security.conf"
WHITELIST_FILE="$IPTV_DIR/ip_whitelist.txt"

setUp() {
    mkdir -p "$IPTV_DIR"
    : > "$SECURITY_FILE"
    : > "$WHITELIST_FILE"
}

tearDown() {
    rm -rf "$IPTV_DIR"
}

test_cfg_escape_quotes() {
    out=$(_cfg_escape 'a"b')
    assertContains "escapes quote" "$out" '\"'
}

test_save_sched_intervals() {
    save_sched "6" "1" "01.01.2024 00:00" "01.01.2024 00:00"
    load_sched
    assertEquals "6" "$PLAYLIST_INTERVAL"
    assertEquals "1" "$EPG_INTERVAL"
}

test_is_interval() {
    _is_interval 6
    assertTrue "6 is valid" $?
}

test_safe_token_strips_meta() {
    out=$(_cfg_safe_token 'ab;$(id)c')
    # Metacharacters stripped; alnum from inside \$() remain
    assertEquals "abidc" "$out"
    case "$out" in *'$'*|*'('*|*')'*|*';'*) fail "metacharacters remain" ;; esac
}

test_is_interval_invalid() {
    if _is_interval 3; then
        fail "3 should be invalid"
    fi
}

. "$SCRIPT_DIR/shunit2"
