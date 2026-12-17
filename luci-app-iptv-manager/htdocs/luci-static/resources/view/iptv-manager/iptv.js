'use strict';
'require view';
'require uci';

return view.extend({
    load: function() {
        return Promise.all([
            L.resolveDefault(uci.load('iptv'), {}),
            L.resolveDefault(uci.load('network'), {})
        ]);
    },

    render: function() {
        var lan_ip = uci.get('network', 'lan', 'ipaddr') || '192.168.1.1';
        if (typeof lan_ip === 'object' && lan_ip.length) lan_ip = lan_ip[0];
        lan_ip = String(lan_ip).split('/')[0];
        var port = uci.get('iptv', 'main', 'port') || '8082';
        var url = 'http://' + lan_ip + ':' + port + '/cgi-bin/admin.cgi';

        var frame = E('iframe', {
            'src': url,
            'style': 'width:100%;height:calc(100vh - 140px);border:none;',
            'frameborder': '0',
            'id': 'iptv-admin-frame'
        });

        var offline = E('div', {
            'style': 'padding:16px;display:none;',
            'id': 'iptv-admin-offline'
        }, [
            E('p', {}, _('IPTV-сервер недоступен на порту %s. Запустите его на вкладке «Сервер».').format(port)),
            E('a', {
                'href': L.url('admin/services/iptv-manager/server'),
                'class': 'btn cbi-button'
            }, _('Открыть вкладку Сервер'))
        ]);

        frame.addEventListener('error', function() {
            offline.style.display = 'block';
            frame.style.display = 'none';
        });

        // Probe health
        setTimeout(function() {
            var x = new XMLHttpRequest();
            x.open('GET', 'http://' + lan_ip + ':' + port + '/cgi-bin/admin.cgi?action=health', true);
            x.timeout = 4000;
            x.onload = function() { /* ok */ };
            x.onerror = x.ontimeout = function() {
                offline.style.display = 'block';
            };
            try { x.send(); } catch (e) { offline.style.display = 'block'; }
        }, 500);

        return E([
            E('h2', {}, _('IPTV')),
            E('p', {}, _('Управление каналами')),
            offline,
            frame
        ]);
    }
});
