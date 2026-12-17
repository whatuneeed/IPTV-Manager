#!/bin/sh
# Generate admin.cgi / epg.cgi / player / admin into /www/iptv
# Safe to call from init and install (no interactive menu).
set -e
HOME_DIR="${IPTV_MANAGER_HOME:-/usr/share/iptv-manager}"
IPTV_MANAGER_HOME="$HOME_DIR"
export IPTV_MANAGER_HOME

. "$HOME_DIR/lib/core.sh"
. "$HOME_DIR/lib/logger.sh"
. "$HOME_DIR/lib/cgi.sh"

mkdir -p /www/iptv/cgi-bin /www/iptv/vendor /www/cgi-bin

cgi_generate_admin /www/iptv/cgi-bin/admin.cgi
cgi_generate_epg /www/iptv/cgi-bin/epg.cgi

if [ -f "$HOME_DIR/admin.html" ]; then
    cp "$HOME_DIR/admin.html" /www/iptv/admin.html
elif [ -f /www/luci-static/resources/view/iptv-manager/admin.html ]; then
    cp /www/luci-static/resources/view/iptv-manager/admin.html /www/iptv/admin.html
fi

if [ -f "$HOME_DIR/player.html" ]; then
    cp "$HOME_DIR/player.html" /www/iptv/player.html
elif [ -f /etc/iptv/player.html ]; then
    cp /etc/iptv/player.html /www/iptv/player.html
fi

if [ -f "$HOME_DIR/vendor/hls.min.js" ]; then
    cp "$HOME_DIR/vendor/hls.min.js" /www/iptv/vendor/hls.min.js
fi

ln -sf /www/iptv/cgi-bin/epg.cgi /www/iptv/epg.xml 2>/dev/null || true

# LuCI srv.cgi
if [ -f /www/luci-static/resources/view/iptv-manager/srv.cgi ]; then
    cp /www/luci-static/resources/view/iptv-manager/srv.cgi /www/cgi-bin/srv.cgi
    chmod 755 /www/cgi-bin/srv.cgi
fi
if [ -f /www/luci-static/resources/view/iptv-manager/srv.html ]; then
    cp /www/luci-static/resources/view/iptv-manager/srv.html /www/cgi-bin/srv.html
fi

# Verify
[ -f /www/iptv/cgi-bin/admin.cgi ] || { echo "ERROR: admin.cgi missing" >&2; exit 1; }
[ -f /www/iptv/admin.html ] || { echo "ERROR: admin.html missing" >&2; exit 1; }
[ -f /www/iptv/player.html ] || { echo "ERROR: player.html missing" >&2; exit 1; }
echo "OK: assets generated"
