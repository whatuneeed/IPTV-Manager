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
        var url = 'http://' + lan_ip + ':' + port + '/player.html';

        var frame = E('iframe', {
            'src': url,
            'style': 'width:100%;height:calc(100vh - 140px);border:none;',
            'frameborder': '0',
            'allowfullscreen': 'true',
            'allow': 'fullscreen; picture-in-picture',
            'id': 'iptv-player-frame'
        });

        var offline = E('div', {
            'style': 'padding:16px;display:none;',
            'id': 'iptv-player-offline'
        }, [
            E('p', {}, _('Плеер недоступен — IPTV-сервер не отвечает на порту %s.').format(port)),
            E('a', {
                'href': L.url('admin/services/iptv-manager/server'),
                'class': 'btn cbi-button'
            }, _('Открыть вкладку Сервер'))
        ]);

        setTimeout(function() {
            var x = new XMLHttpRequest();
            x.open('GET', 'http://' + lan_ip + ':' + port + '/cgi-bin/admin.cgi?action=health', true);
            x.timeout = 4000;
            x.onerror = x.ontimeout = function() {
                offline.style.display = 'block';
            };
            try { x.send(); } catch (e) { offline.style.display = 'block'; }
        }, 500);

        return E([
            E('h2', {}, _('Плеер')),
            E('p', {}, _('Просмотр IPTV каналов')),
            offline,
            frame
        ]);
    }
});
