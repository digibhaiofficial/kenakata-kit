/* Kenakata Kit: Menu widget (3.33.0). Loaded only on pages that show the widget; no jQuery.
   On load it only moves each panel to <body> (so a sticky header's stacking cannot cover it) and binds one click
   handler; the sub-menu buttons are added the first time a panel opens. */
(function () {
	'use strict';
	var editor = function () { return document.body && document.body.classList.contains('elementor-editor-active'); };
	var openPanel = null;

	function focusables(box) {
		return Array.prototype.filter.call(
			box.querySelectorAll('a[href], button:not([disabled]), input:not([disabled]), select, textarea, [tabindex]:not([tabindex="-1"])'),
			function (el) { return el.offsetWidth || el.offsetHeight || el.getClientRects().length; }
		);
	}

	function addSubButtons(panel) {
		if (panel.kkSubs) { return; }
		panel.kkSubs = true;
		var lis = panel.querySelectorAll('.kk-menu-panel__list li.menu-item-has-children');
		Array.prototype.forEach.call(lis, function (li, i) {
			var sub = li.querySelector(':scope > .sub-menu');
			var link = li.querySelector(':scope > a');
			if (!sub) { return; }
			var id = panel.id + '-sub-' + i;
			sub.id = id;
			var b = document.createElement('button');
			b.type = 'button';
			b.className = 'kk-menu-panel__sub';
			b.setAttribute('aria-expanded', li.classList.contains('current-menu-ancestor') ? 'true' : 'false');
			b.setAttribute('aria-controls', id);
			b.setAttribute('aria-label', (link ? link.textContent.trim() + ': ' : '') + (panel.getAttribute('data-kk-sub-label') || 'Sub-menu'));
			if (li.classList.contains('current-menu-ancestor')) { li.classList.add('is-sub-open'); }
			sub.parentNode.insertBefore(b, sub);
		});
	}

	function toggleSub(li) {
		var b = li.querySelector(':scope > .kk-menu-panel__sub');
		var on = !li.classList.contains('is-sub-open');
		li.classList.toggle('is-sub-open', on);
		if (b) { b.setAttribute('aria-expanded', on ? 'true' : 'false'); }
	}

	function close(panel, keepFocus) {
		if (!panel || !panel.classList.contains('is-open')) { return; }
		panel.classList.remove('is-open');
		document.documentElement.classList.remove('kk-menu-lock');
		var t = panel.kkToggle;
		if (t) { t.setAttribute('aria-expanded', 'false'); }
		openPanel = null;
		var speed = parseFloat(getComputedStyle(panel).getPropertyValue('--kk-mp-speed')) || 0;
		clearTimeout(panel.kkTimer);
		panel.kkTimer = setTimeout(function () {
			if (!panel.classList.contains('is-open')) { panel.hidden = true; }
		}, speed + 30);
		if (t && !keepFocus) { try { t.focus({ preventScroll: true }); } catch (e) { t.focus(); } }
	}

	function open(panel) {
		if (openPanel && openPanel !== panel) { close(openPanel, true); }
		addSubButtons(panel);
		clearTimeout(panel.kkTimer);
		if (panel.classList.contains('kk-menu-panel--drop') && panel.kkRoot) {
			var bar = panel.kkRoot.closest('header, .elementor-location-header, [data-elementor-type="header"], .e-con, .elementor-section') || panel.kkRoot;
			panel.style.setProperty('--kk-mp-top', Math.max(0, Math.round(bar.getBoundingClientRect().bottom)) + 'px');
		}
		panel.hidden = false;
		void panel.offsetWidth; // let the closed state paint first, so the slide animates
		panel.classList.add('is-open');
		if (!editor()) { document.documentElement.classList.add('kk-menu-lock'); }
		if (panel.kkToggle) { panel.kkToggle.setAttribute('aria-expanded', 'true'); }
		openPanel = panel;
		var box = panel.querySelector('.kk-menu-panel__box');
		var first = box && (focusables(box)[0] || box);
		if (first) { try { first.focus({ preventScroll: true }); } catch (e) { first.focus(); } }
	}

	function init(root) {
		if (!root || root.kkMenu || root.closest('.elementor-sticky__spacer')) {
			// A hidden copy made by Elementor's sticky header: drop its panel so ids stay unique.
			if (root && !root.kkMenu && root.closest('.elementor-sticky__spacer')) {
				var dup = root.querySelector('.kk-menu-panel');
				if (dup) { dup.parentNode.removeChild(dup); }
			}
			return;
		}
		root.kkMenu = true;
		var toggle = root.querySelector('.kk-menu__toggle');
		var panel = root.querySelector('.kk-menu-panel');
		if (toggle && panel) {
			panel.kkToggle = toggle;
			panel.kkRoot = root;
			panel.kkCloseClick = root.hasAttribute('data-kk-close-click');
			if (!editor()) {
				// One panel per id: remove an older copy (e.g. a header printed twice), then move this one to <body>.
				var old = document.querySelectorAll('body > .kk-menu-panel');
				Array.prototype.forEach.call(old, function (p) { if (p.id === panel.id && p !== panel) { p.parentNode.removeChild(p); } });
				document.body.appendChild(panel);
			}
			toggle.addEventListener('click', function (e) {
				e.preventDefault();
				if (panel.classList.contains('is-open') && !panel.classList.contains('is-editor-open')) { close(panel); } else { panel.classList.remove('is-editor-open'); open(panel); }
			});
			panel.addEventListener('click', function (e) {
				var t = e.target;
				if (t.closest('[data-kk-menu-close]')) { e.preventDefault(); close(panel); return; }
				var sb = t.closest('.kk-menu-panel__sub');
				if (sb) { e.preventDefault(); toggleSub(sb.parentNode); return; }
				var a = t.closest('.kk-menu-panel__list a');
				if (!a) { return; }
				var li = a.parentNode;
				var href = (a.getAttribute('href') || '').trim();
				if (li.classList.contains('menu-item-has-children') && (href === '' || href === '#')) {
					e.preventDefault();
					toggleSub(li);
					return;
				}
				// A link to a place on this page, or the setting "close when a link is tapped": close the panel.
				if (panel.kkCloseClick || href.charAt(0) === '#') { close(panel, true); }
			});
		}
		// Desktop drop-downs near the right edge open to the left.
		var nav = root.querySelector('.kk-menu__nav');
		if (nav) {
			nav.addEventListener('mouseover', flip);
			nav.addEventListener('focusin', flip);
		}
	}

	function flip(e) {
		var li = e.target.closest && e.target.closest('li.menu-item-has-children');
		if (!li) { return; }
		var sub = li.querySelector(':scope > .sub-menu');
		if (!sub || sub.kkFlipChecked) { return; }
		sub.kkFlipChecked = true;
		var r = sub.getBoundingClientRect();
		if (r.right > (window.innerWidth || document.documentElement.clientWidth) - 4) { sub.classList.add('kk-menu--flip'); }
	}

	document.addEventListener('keydown', function (e) {
		if (!openPanel) { return; }
		if (e.key === 'Escape' || e.key === 'Esc') { close(openPanel); return; }
		if (e.key === 'Tab') {
			var box = openPanel.querySelector('.kk-menu-panel__box');
			var f = box ? focusables(box) : [];
			if (!f.length) { return; }
			var first = f[0], last = f[f.length - 1];
			if (e.shiftKey && (document.activeElement === first || document.activeElement === box)) { e.preventDefault(); last.focus(); } else if (!e.shiftKey && document.activeElement === last) { e.preventDefault(); first.focus(); }
		}
	});

	// The screen grew past the point where the menu button shows: close the panel.
	var rz;
	window.addEventListener('resize', function () {
		clearTimeout(rz);
		rz = setTimeout(function () {
			if (openPanel && openPanel.kkToggle && !openPanel.kkToggle.offsetParent && !openPanel.classList.contains('is-editor-open')) { close(openPanel, true); }
		}, 150);
	});
	// Back / forward cache: never come back to a page with the panel open and scrolling locked.
	window.addEventListener('pageshow', function (e) { if (e.persisted && openPanel) { close(openPanel, true); } });

	function scan() { Array.prototype.forEach.call(document.querySelectorAll('[data-kk-menu]'), init); }
	if (document.readyState === 'loading') { document.addEventListener('DOMContentLoaded', scan); } else { scan(); }
	// Elementor (editor and site): widgets can be drawn again after the page loaded.
	var hooked = false;
	function hook() {
		var ef = window.elementorFrontend;
		if (hooked || !ef || !ef.hooks) { return; }
		hooked = true;
		ef.hooks.addAction('frontend/element_ready/kk-menu.default', function ($el) {
			var el = $el && $el[0] ? $el[0] : $el;
			if (el && el.querySelector) { init(el.querySelector('[data-kk-menu]')); }
		});
	}
	hook();
	if (window.jQuery) { window.jQuery(window).on('elementor/frontend/init', hook); }
	window.addEventListener('elementor/frontend/init', hook);
}());
