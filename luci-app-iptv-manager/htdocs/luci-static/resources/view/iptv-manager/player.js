'use strict';
'require view';

/* Legacy path — redirect to unified app (player tab) */
return view.extend({
	render: function() {
		window.location.replace(L.url('admin/services/iptv-manager') + '#player');
		return E('p', {}, _('Переход в IPTV Manager…'));
	}
});
