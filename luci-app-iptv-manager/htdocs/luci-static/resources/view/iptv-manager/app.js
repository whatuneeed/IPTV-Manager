'use strict';
'require view';
'require uci';

return view.extend({
	handleSaveApply: null,
	handleSave: null,
	handleReset: null,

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

		function colorIsDark(cssColor) {
			if (!cssColor) return null;
			var m = String(cssColor).match(/rgba?\((\d+),\s*(\d+),\s*(\d+)/);
			if (!m) return null;
			return ((+m[1] * 299 + +m[2] * 587 + +m[3] * 114) / 1000) < 140;
		}

		function luciIsDark() {
			try {
				var root = document.documentElement;
				var body = document.body;
				var darkAttr = root.getAttribute('data-darkmode')
					|| root.getAttribute('data-theme')
					|| (body && body.getAttribute('data-theme'));
				if (darkAttr === 'true' || darkAttr === 'dark') return true;
				if (darkAttr === 'false' || darkAttr === 'light') return false;

				var cls = ((root.className || '') + ' ' + ((body && body.className) || '')).toLowerCase();
				if (/\b(darkmode|theme-dark|mod-dark|dark-mode)\b/.test(cls) || /(^|\s)dark(\s|$)/.test(cls))
					return true;
				if (/\b(theme-light|mod-light|light-mode)\b/.test(cls) || /(^|\s)light(\s|$)/.test(cls))
					return false;

				try {
					var keys = ['darkMode', 'darkmode', 'theme', 'luci-theme', 'appearance', 'color-scheme'];
					for (var i = 0; i < keys.length; i++) {
						var v = (localStorage.getItem(keys[i]) || '').toLowerCase();
						if (v === 'true' || v === 'dark' || v === '1' || v === 'darkmode') return true;
						if (v === 'false' || v === 'light' || v === '0') return false;
					}
				} catch (e) {}

				var cs = getComputedStyle(root);
				if ((cs.colorScheme || '').indexOf('dark') >= 0) return true;
				if ((cs.colorScheme || '').indexOf('light') >= 0) return false;

				var probe = body || root;
				var samples = [
					cs.getPropertyValue('--background-color-high'),
					cs.getPropertyValue('--background-color'),
					getComputedStyle(probe).backgroundColor
				];
				var main = document.querySelector('#maincontent, .main, .container, #view');
				if (main) samples.push(getComputedStyle(main).backgroundColor);
				for (var s = 0; s < samples.length; s++) {
					var dark = colorIsDark(samples[s]);
					if (dark !== null) return dark;
				}
			} catch (e) {}
			return false;
		}

		function themeUrls() {
			var theme = luciIsDark() ? 'dark' : 'light';
			return {
				theme: theme,
				admin: base + '/cgi-bin/admin.cgi?embed=1&theme=' + theme,
				player: base + '/player.html?embed=1&theme=' + theme,
				frameBg: theme === 'dark' ? '#0e1218' : '#f4f5f7'
			};
		}

		var urls = themeUrls();
		var adminUrl = urls.admin;
		var playerUrl = urls.player;
		var playerUrlRaw = base + '/player.html';
		var plUrl = base + '/playlist.m3u';
		var epgUrl = base + '/epg.xml';
		var frameBg = urls.frameBg;

		var hash = (location.hash || '').replace(/^#/, '');
		var mode = (hash === 'player') ? 'player' : 'admin';

		var style = E('style', {}, [
			'.iptv-app{display:flex;flex-direction:column;gap:6px;margin:0}',
			'.iptv-chrome{display:flex;flex-wrap:wrap;align-items:center;gap:8px 12px;padding:0 0 8px;border:0;border-bottom:1px solid var(--border-color-medium,rgba(127,127,127,.25));border-radius:0;background:transparent}',
			'.iptv-status{display:inline-flex;align-items:center;gap:6px;font-size:12px;color:var(--text-color-medium,#888)}',
			'.iptv-dot{width:7px;height:7px;border-radius:50%;background:#8b939e;flex-shrink:0}',
			'.iptv-dot.ok{background:#1a7f37}.iptv-dot.bad{background:#c62828}.iptv-dot.warn{background:#9a6700}',
			'.iptv-tabs{display:inline-flex;gap:0;padding:0;border-radius:0;background:transparent}',
			'.iptv-tab{padding:6px 10px;border:none;border-bottom:2px solid transparent;border-radius:0;background:transparent;cursor:pointer;font-size:13px;font-weight:500;color:var(--text-color-medium,#888);margin-bottom:-9px}',
			'.iptv-tab.on{background:transparent;color:inherit;border-bottom-color:var(--primary-color,#2f6fed);font-weight:650}',
			'.iptv-actions{display:flex;flex-wrap:wrap;gap:6px;align-items:center;margin-left:auto}',
			'.iptv-btn{padding:5px 10px;border-radius:6px;border:1px solid var(--border-color-medium,rgba(127,127,127,.35));background:transparent;color:inherit;cursor:pointer;font-size:12px;font-weight:600}',
			'.iptv-btn.primary{background:var(--primary-color,#2f6fed);border-color:var(--primary-color,#2f6fed);color:#fff}',
			'.iptv-btn.danger{background:transparent;border-color:#c62828;color:#c62828}',
			'.iptv-btn:disabled{opacity:.55;cursor:not-allowed}',
			'.iptv-more{position:relative}',
			'.iptv-menu{display:none;position:absolute;right:0;top:calc(100% + 4px);min-width:200px;z-index:20;padding:4px;border-radius:8px;border:1px solid var(--border-color-medium,rgba(127,127,127,.35));background:var(--background-color-high,#1a1a1a)}',
			'.iptv-menu.open{display:block}',
			'.iptv-menu button,.iptv-menu a{display:block;width:100%;text-align:left;padding:8px 10px;border:none;border-radius:6px;background:transparent;color:inherit;font-size:12px;cursor:pointer;text-decoration:none}',
			'.iptv-menu button:hover,.iptv-menu a:hover{background:var(--background-color-low,rgba(127,127,127,.15))}',
			'.iptv-frame-wrap{border:0;border-radius:0;overflow:hidden;min-height:420px;background:' + frameBg + '}',
			'.iptv-frame{width:100%;height:calc(100vh - 150px);min-height:420px;border:0;display:block;background:' + frameBg + '}',
			'.iptv-app.mode-player .iptv-frame{height:calc(100vh - 130px);background:#0b0f14}',
			'.iptv-offline{display:none;padding:16px;font-size:13px;color:var(--text-color-medium,#888)}',
			'.iptv-offline.show{display:block}',
			/* Hide residual LuCI map footer if theme still injects it */
			'.cbi-page-actions{display:none!important}',
			'@media (max-width:720px){.iptv-frame{height:calc(100vh - 190px)}.iptv-app.mode-player .iptv-frame{height:calc(100vh - 170px)}.iptv-chrome{gap:6px}}'
		].join(''));
		var root = E('div', { 'class': 'iptv-app' + (mode === 'player' ? ' mode-player' : '') });

		var statusDot = E('span', { 'class': 'iptv-dot warn' });
		var statusText = E('span', {}, _('…'));
		var statusChip = E('span', { 'class': 'iptv-status' }, [statusDot, statusText]);

		var tabAdmin = E('button', { 'class': 'iptv-tab' + (mode === 'admin' ? ' on' : ''), 'type': 'button' }, _('Админка'));
		var tabPlayer = E('button', { 'class': 'iptv-tab' + (mode === 'player' ? ' on' : ''), 'type': 'button' }, _('Плеер'));
		var tabs = E('div', { 'class': 'iptv-tabs' }, [tabAdmin, tabPlayer]);

		var btnToggle = E('button', { 'class': 'iptv-btn primary', 'type': 'button' }, _('Запустить'));
		var btnMore = E('button', { 'class': 'iptv-btn', 'type': 'button' }, _('⋯'));
		var menu = E('div', { 'class': 'iptv-menu' });

		function menuBtn(label, fn) {
			var b = E('button', { 'type': 'button' }, label);
			b.addEventListener('click', function(ev) {
				ev.preventDefault();
				menu.classList.remove('open');
				fn();
			});
			return b;
		}

		function copyText(url) {
			if (navigator.clipboard && navigator.clipboard.writeText) {
				navigator.clipboard.writeText(url);
				return;
			}
			var i = E('input', { 'value': url });
			document.body.appendChild(i);
			i.select();
			try { document.execCommand('copy'); } catch (e) {}
			document.body.removeChild(i);
		}

		menu.appendChild(menuBtn(_('Копировать playlist.m3u'), function() { copyText(plUrl); }));
		menu.appendChild(menuBtn(_('Копировать epg.xml'), function() { copyText(epgUrl); }));
		menu.appendChild(E('a', { 'href': adminUrl, 'target': '_blank', 'rel': 'noopener' }, _('Открыть админку :%s').format(port)));
		menu.appendChild(E('a', { 'href': playerUrlRaw, 'target': '_blank', 'rel': 'noopener' }, _('Открыть плеер :%s').format(port)));
		function toggleFrameFullscreen() {
			var el = frame;
			var cur = document.fullscreenElement || document.webkitFullscreenElement || null;
			if (cur) {
				var ex = document.exitFullscreen || document.webkitExitFullscreen;
				if (ex) ex.call(document);
				return;
			}
			var req = el.requestFullscreen || el.webkitRequestFullscreen || el.webkitRequestFullScreen;
			if (req) {
				try {
					var p = req.call(el);
					if (p && p.catch) p.catch(function() {});
				} catch (e) {}
			}
		}

		var btnFsItem = menuBtn(_('На весь экран'), function() { toggleFrameFullscreen(); });
		menu.appendChild(btnFsItem);

		var moreWrap = E('div', { 'class': 'iptv-more' }, [btnMore, menu]);
		btnMore.addEventListener('click', function(ev) {
			ev.stopPropagation();
			menu.classList.toggle('open');
		});
		document.addEventListener('click', function() { menu.classList.remove('open'); });

		window.addEventListener('message', function(ev) {
			try {
				if (!ev.data || ev.data.type !== 'iptv-fullscreen') return;
				toggleFrameFullscreen();
			} catch (e) {}
		});

		var frame = E('iframe', {
			'class': 'iptv-frame',
			'id': 'iptv-app-frame',
			'src': mode === 'player' ? playerUrl : adminUrl,
			'allowfullscreen': 'true',
			'webkitallowfullscreen': 'true',
			'mozallowfullscreen': 'true',
			'allow': 'fullscreen *; picture-in-picture *'
		});
		var offline = E('div', { 'class': 'iptv-offline' }, [
			E('p', {}, _('Сервер на порту %s не отвечает. Нажмите «Запустить».').format(port))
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
					btnToggle.textContent = _('Остановить');
					btnToggle.className = 'iptv-btn danger';
				} else {
					btnToggle.textContent = _('Запустить');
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
					setStatus(running, running ? _('Работает') : _('Стоп'));
					offline.classList.toggle('show', !running);
					frame.style.display = running ? 'block' : 'none';
				} catch (e) {
					running = false;
					setStatus(false, _('CGI?'));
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
			root.classList.toggle('mode-player', mode === 'player');
			tabAdmin.classList.toggle('on', mode === 'admin');
			tabPlayer.classList.toggle('on', mode === 'player');
			try { history.replaceState(null, '', '#' + mode); } catch (e) {}
			var u = themeUrls();
			adminUrl = u.admin;
			playerUrl = u.player;
			frameBg = u.frameBg;
			frame.style.background = mode === 'player' ? '#0b0f14' : frameBg;
			if (frameWrap) frameWrap.style.background = mode === 'player' ? '#0b0f14' : frameBg;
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

		var chrome = E('div', { 'class': 'iptv-chrome' }, [
			statusChip,
			tabs,
			E('div', { 'class': 'iptv-actions' }, [btnToggle, moreWrap])
		]);

		setMode(mode);
		setTimeout(refreshStatus, 300);
		setInterval(refreshStatus, 12000);

		root.appendChild(style);
		root.appendChild(chrome);
		root.appendChild(frameWrap);
		return root;
	}
});
