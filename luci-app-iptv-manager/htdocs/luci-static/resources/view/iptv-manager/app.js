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
		var base = 'http://' + lan_ip + ':' + port;
		var adminUrl = base + '/cgi-bin/admin.cgi';
		var playerUrl = base + '/player.html';
		var plUrl = base + '/playlist.m3u';
		var epgUrl = base + '/epg.xml';

		var hash = (location.hash || '').replace(/^#/, '');
		var mode = (hash === 'player') ? 'player' : 'admin';

		var style = E('style', {}, [
			'.iptv-app{display:flex;flex-direction:column;gap:10px;margin:-4px 0 0}',
			'.iptv-chrome{background:var(--background-color-high, #fff);border:1px solid var(--border-color-medium, #dce1e6);border-radius:10px;padding:12px 14px;box-shadow:0 1px 2px rgba(0,0,0,.05)}',
			'.iptv-chrome-top{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:10px;margin-bottom:10px}',
			'.iptv-brand{font-size:16px;font-weight:700;letter-spacing:-.02em}',
			'.iptv-brand span{display:block;font-size:11px;font-weight:500;color:var(--text-color-medium, #5c6570);margin-top:2px}',
			'.iptv-actions{display:flex;flex-wrap:wrap;gap:8px;align-items:center}',
			'.iptv-chip{display:inline-flex;align-items:center;gap:6px;border:1px solid var(--border-color-medium, #dce1e6);border-radius:999px;padding:5px 10px;font-size:12px;color:var(--text-color-medium, #5c6570);background:var(--background-color-low, #f7f8fa)}',
			'.iptv-dot{width:8px;height:8px;border-radius:50%;background:#8b939e}',
			'.iptv-dot.ok{background:#15803d}.iptv-dot.bad{background:#b91c1c}.iptv-dot.warn{background:#b45309}',
			'.iptv-btn{padding:7px 12px;border-radius:8px;border:1px solid var(--border-color-medium, #dce1e6);background:var(--background-color-low, #f7f8fa);color:inherit;cursor:pointer;font-size:12px;font-weight:600}',
			'.iptv-btn.primary{background:#2563eb;border-color:#2563eb;color:#fff}',
			'.iptv-btn.danger{background:#b91c1c;border-color:#b91c1c;color:#fff}',
			'.iptv-btn:disabled{opacity:.55;cursor:not-allowed}',
			'.iptv-tabs{display:flex;gap:4px;background:var(--background-color-low, #f7f8fa);border-radius:8px;padding:3px}',
			'.iptv-tab{flex:1;min-width:90px;padding:8px 12px;border:none;border-radius:6px;background:transparent;cursor:pointer;font-size:13px;font-weight:500;color:var(--text-color-medium, #5c6570)}',
			'.iptv-tab.on{background:#2563eb;color:#fff}',
			'.iptv-links{display:flex;flex-wrap:wrap;gap:8px;margin-top:10px}',
			'.iptv-link{display:inline-flex;align-items:center;gap:8px;max-width:100%;border:1px solid var(--border-color-medium, #dce1e6);border-radius:8px;padding:6px 8px;font-size:11px;background:var(--background-color-low, #f7f8fa)}',
			'.iptv-link code{color:#2563eb;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;max-width:min(70vw,380px)}',
			'.iptv-link button{flex-shrink:0;padding:3px 7px;border-radius:6px;border:1px solid var(--border-color-medium, #dce1e6);background:#fff;cursor:pointer;font-size:11px}',
			'.iptv-frame-wrap{background:var(--background-color-high, #fff);border:1px solid var(--border-color-medium, #dce1e6);border-radius:10px;overflow:hidden;min-height:420px}',
			'.iptv-frame{width:100%;height:calc(100vh - 220px);min-height:420px;border:0;display:block;background:#eef1f4}',
			'.iptv-offline{display:none;padding:16px;font-size:13px;color:var(--text-color-medium, #5c6570)}',
			'.iptv-offline.show{display:block}',
			'@media (max-width:720px){.iptv-frame{height:calc(100vh - 280px);min-height:360px}.iptv-brand{font-size:15px}}'
		].join(''));

		var statusDot = E('span', { 'class': 'iptv-dot warn' });
		var statusText = E('span', {}, _('Проверка…'));
		var statusChip = E('span', { 'class': 'iptv-chip' }, [statusDot, statusText]);

		var btnToggle = E('button', { 'class': 'iptv-btn primary', 'type': 'button' }, _('▶ Запустить'));
		var btnOpen = E('a', {
			'class': 'iptv-btn',
			'href': adminUrl,
			'target': '_blank',
			'rel': 'noopener'
		}, _('Открыть :%s').format(port));
		var btnFs = E('button', { 'class': 'iptv-btn', 'type': 'button' }, _('На весь экран'));

		var tabAdmin = E('button', { 'class': 'iptv-tab' + (mode === 'admin' ? ' on' : ''), 'type': 'button', 'data-mode': 'admin' }, _('Админка'));
		var tabPlayer = E('button', { 'class': 'iptv-tab' + (mode === 'player' ? ' on' : ''), 'type': 'button', 'data-mode': 'player' }, _('Плеер'));
		var tabs = E('div', { 'class': 'iptv-tabs' }, [tabAdmin, tabPlayer]);

		function copyBtn(url) {
			var b = E('button', { 'type': 'button' }, _('Копировать'));
			b.addEventListener('click', function() {
				if (navigator.clipboard && navigator.clipboard.writeText) {
					navigator.clipboard.writeText(url).then(function() { b.textContent = _('Скопировано'); setTimeout(function(){ b.textContent = _('Копировать'); }, 1200); });
				} else {
					var i = E('input', { 'value': url });
					document.body.appendChild(i); i.select();
					try { document.execCommand('copy'); } catch (e) {}
					document.body.removeChild(i);
					b.textContent = _('Скопировано');
					setTimeout(function(){ b.textContent = _('Копировать'); }, 1200);
				}
			});
			return b;
		}

		var links = E('div', { 'class': 'iptv-links' }, [
			E('div', { 'class': 'iptv-link' }, [E('code', {}, plUrl), copyBtn(plUrl)]),
			E('div', { 'class': 'iptv-link' }, [E('code', {}, epgUrl), copyBtn(epgUrl)])
		]);

		var frame = E('iframe', {
			'class': 'iptv-frame',
			'id': 'iptv-app-frame',
			'src': mode === 'player' ? playerUrl : adminUrl,
			'allowfullscreen': 'true',
			'allow': 'fullscreen; picture-in-picture'
		});
		var offline = E('div', { 'class': 'iptv-offline', 'id': 'iptv-app-offline' }, [
			E('p', {}, _('IPTV-сервер на порту %s не отвечает. Запустите его кнопкой выше.').format(port))
		]);
		var frameWrap = E('div', { 'class': 'iptv-frame-wrap' }, [offline, frame]);

		var running = false;
		var busy = false;

		function setStatus(ok, label) {
			statusDot.className = 'iptv-dot ' + (ok === true ? 'ok' : ok === false ? 'bad' : 'warn');
			statusText.textContent = label;
			btnToggle.disabled = busy;
			if (!busy) {
				if (ok) {
					btnToggle.textContent = _('● Остановить');
					btnToggle.className = 'iptv-btn danger';
				} else {
					btnToggle.textContent = _('▶ Запустить');
					btnToggle.className = 'iptv-btn primary';
				}
			}
		}

		function refreshStatus() {
			var x = new XMLHttpRequest();
			x.open('GET', '/cgi-bin/srv.cgi?action=status', true);
			x.timeout = 4000;
			x.onload = function() {
				try {
					var r = JSON.parse(x.responseText);
					running = !!(r.ok && r.running);
					setStatus(running, running ? _('Работает') : _('Остановлен'));
					offline.classList.toggle('show', !running);
					frame.style.display = running ? 'block' : 'none';
				} catch (e) {
					running = false;
					setStatus(false, _('CGI недоступен'));
					offline.classList.add('show');
					frame.style.display = 'none';
				}
			};
			x.onerror = x.ontimeout = function() {
				running = false;
				setStatus(null, _('Нет ответа'));
				offline.classList.add('show');
				frame.style.display = 'none';
			};
			x.send();
		}

		function setMode(next) {
			mode = next;
			tabAdmin.classList.toggle('on', mode === 'admin');
			tabPlayer.classList.toggle('on', mode === 'player');
			btnOpen.href = mode === 'player' ? playerUrl : adminUrl;
			btnOpen.textContent = mode === 'player' ? _('Плеер :%s').format(port) : _('Админка :%s').format(port);
			try { history.replaceState(null, '', '#' + mode); } catch (e) {}
			if (running) {
				frame.style.display = 'block';
				offline.classList.remove('show');
				frame.src = mode === 'player' ? playerUrl : adminUrl;
			}
		}

		tabAdmin.addEventListener('click', function() { setMode('admin'); });
		tabPlayer.addEventListener('click', function() { setMode('player'); });

		btnToggle.addEventListener('click', function() {
			if (busy) return;
			busy = true;
			btnToggle.disabled = true;
			btnToggle.textContent = _('…');
			var action = running ? 'stop' : 'start';
			var x = new XMLHttpRequest();
			x.open('GET', '/cgi-bin/srv.cgi?action=' + action, true);
			x.timeout = 15000;
			x.onload = x.onerror = x.ontimeout = function() {
				setTimeout(function() {
					busy = false;
					refreshStatus();
					if (action === 'start') {
						setTimeout(function() {
							frame.src = mode === 'player' ? playerUrl : adminUrl;
						}, 1200);
					}
				}, 2500);
			};
			x.send();
		});

		btnFs.addEventListener('click', function() {
			var el = frame;
			if (!el) return;
			if (el.requestFullscreen) el.requestFullscreen();
			else if (el.webkitRequestFullscreen) el.webkitRequestFullscreen();
		});

		var chrome = E('div', { 'class': 'iptv-chrome' }, [
			E('div', { 'class': 'iptv-chrome-top' }, [
				E('div', { 'class': 'iptv-brand' }, [
					_('IPTV Manager'),
					E('span', {}, _('Админка, плеер и сервер в одном месте'))
				]),
				E('div', { 'class': 'iptv-actions' }, [statusChip, btnToggle, btnOpen, btnFs])
			]),
			tabs,
			links
		]);

		setMode(mode);
		setTimeout(refreshStatus, 300);
		setInterval(refreshStatus, 12000);

		return E('div', { 'class': 'iptv-app' }, [
			style,
			E('h2', { 'style': 'display:none' }, _('IPTV Manager')),
			chrome,
			frameWrap
		]);
	}
});
