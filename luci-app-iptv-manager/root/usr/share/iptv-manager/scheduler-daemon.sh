#!/bin/sh
# IPTV Manager scheduler daemon (procd)
HOME_DIR="/usr/share/iptv-manager"
. "$HOME_DIR/lib/core.sh"
. "$HOME_DIR/lib/logger.sh"
. "$HOME_DIR/lib/playlist.sh"
. "$HOME_DIR/lib/epg.sh"
. "$HOME_DIR/lib/telegram.sh"
. "$HOME_DIR/lib/catchup.sh"
. "$HOME_DIR/lib/scheduler.sh"
scheduler_run_loop
