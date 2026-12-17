include $(TOPDIR)/rules.mk

LUCI_TITLE:=LuCI IPTV Manager - IPTV playlist, EPG and catchup management
LUCI_DEPENDS:=+uhttpd +gzip +wget-ssl +libopenssl +busybox
LUCI_PKGARCH:=all
PKG_VERSION:=3.30.1
PKG_RELEASE:=1
PKG_LICENSE:=MIT
PKG_MAINTAINER:=IPTV Manager Project

define Package/luci-app-iptv-manager/conffiles
/etc/config/iptv
/etc/iptv/
endef

define Package/luci-app-iptv-manager/postinst
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || {
    mkdir -p /etc/iptv /www/iptv /www/iptv/cgi-bin /www/cgi-bin
    ln -sf /usr/share/iptv-manager/IPTV-Manager.sh /usr/bin/iptv 2>/dev/null
    if [ -f /www/luci-static/resources/view/iptv-manager/srv.cgi ]; then
        cp /www/luci-static/resources/view/iptv-manager/srv.cgi /www/cgi-bin/srv.cgi
        chmod 755 /www/cgi-bin/srv.cgi
    fi
    if [ -f /etc/uci-defaults/99-luci-iptv-manager ]; then
        ( . /etc/uci-defaults/99-luci-iptv-manager ) && rm -f /etc/uci-defaults/99-luci-iptv-manager
    fi
    # Generate CGI/player into docroot; sync admin.html from share (single source)
    if [ -f /usr/share/iptv-manager/generate-assets.sh ]; then
        sh /usr/share/iptv-manager/generate-assets.sh >/dev/null 2>&1 || true
    else
        sh /usr/share/iptv-manager/IPTV-Manager.sh --server >/dev/null 2>&1 || true
    fi
    if [ -f /usr/share/iptv-manager/admin.html ]; then
        mkdir -p /www/luci-static/resources/view/iptv-manager
        cp /usr/share/iptv-manager/admin.html /www/luci-static/resources/view/iptv-manager/admin.html
    fi
    rm -f /www/luci-static/resources/view/iptv-manager/iptv.js \
          /www/luci-static/resources/view/iptv-manager/player.js \
          /www/luci-static/resources/view/iptv-manager/server.js 2>/dev/null || true
    /etc/init.d/iptv-manager enable 2>/dev/null || true
    /etc/init.d/iptv-manager restart 2>/dev/null || /etc/init.d/iptv-manager start 2>/dev/null || true
    /etc/init.d/rpcd restart 2>/dev/null || true
}
exit 0
endef

define Package/luci-app-iptv-manager/postrm
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || {
    /etc/init.d/iptv-manager stop 2>/dev/null || true
    rm -f /www/cgi-bin/srv.cgi /www/cgi-bin/srv.html
    rm -f /usr/bin/iptv
    /etc/init.d/rpcd restart 2>/dev/null || true
}
exit 0
endef

include $(TOPDIR)/feeds/luci/luci.mk

# call BuildPackage - OpenWrt buildroot signature
