'use strict';
'require view';

/* Legacy path — redirect to unified app */
return view.extend({
	render: function() {
		window.location.replace(L.url('admin/services/iptv-manager') + '#admin');
		return E('p', {}, _('Переход в IPTV Manager…'));
	}
});
