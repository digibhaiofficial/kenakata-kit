// Menu widget (kk-menu) test in headless Chrome, on the Elementor stub page.
// node dev/elementor-test/menu-test.js <base url, e.g. http://localhost:8080> <outdir>
// Needs a WordPress menu (any) with at least one item that has a sub-menu; the stub picks the first menu.
const { spawn } = require('child_process'); const fs = require('fs'); const os = require('os'); const path = require('path');
const [base, out] = process.argv.slice(2); const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let pass = 0, fail = 0;
const ok = (c, msg, extra) => { if (c) { pass++; console.log('  ✓ ' + msg); } else { fail++; console.log('  ✗ ' + msg + (extra ? '  ' + JSON.stringify(extra) : '')); } };

async function browser(W) {
	const port = 9600 + Math.floor(Math.random() * 190); const prof = fs.mkdtempSync(path.join(os.tmpdir(), 'mt-'));
	const p = spawn('/usr/bin/google-chrome', ['--headless=new', '--no-sandbox', '--hide-scrollbars', `--window-size=${W},800`, `--remote-debugging-port=${port}`, `--user-data-dir=${prof}`, 'about:blank'], { stdio: 'ignore' });
	let t; for (let i = 0; i < 40 && !t; i++) { await sleep(250); try { t = (await (await fetch(`http://127.0.0.1:${port}/json/list`)).json()).find((x) => x.type === 'page'); } catch (e) {} }
	const ws = new WebSocket(t.webSocketDebuggerUrl); await new Promise((r) => (ws.onopen = r)); let n = 0; const pend = {}; const errs = [];
	ws.onmessage = (m) => { const d = JSON.parse(m.data); if (d.id && pend[d.id]) { pend[d.id](d); delete pend[d.id]; } if (d.method === 'Runtime.exceptionThrown') errs.push(d.params.exceptionDetails.exception?.description || d.params.exceptionDetails.text); if (d.method === 'Log.entryAdded' && d.params.entry.level === 'error' && !/favicon/.test(d.params.entry.url || '')) errs.push(d.params.entry.text + ' ' + (d.params.entry.url || '')); };
	const send = (method, params = {}) => new Promise((r) => { const id = ++n; pend[id] = r; ws.send(JSON.stringify({ id, method, params })); });
	await send('Page.enable'); await send('Runtime.enable'); await send('Log.enable');
	await send('Emulation.setDeviceMetricsOverride', { width: W, height: 800, deviceScaleFactor: 1, mobile: W < 500 });
	const ev = async (expr) => { const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }); if (r.result.exceptionDetails) throw new Error(JSON.stringify(r.result.exceptionDetails)); return r.result.result.value; };
	const go = async (url) => { await send('Page.navigate', { url }); await sleep(2500); };
	const shot = async (name) => { const s = await send('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(path.join(out, name + '.png'), Buffer.from(s.result.data, 'base64')); };
	const click = async (x, y) => { for (const type of ['mousePressed', 'mouseReleased']) await send('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 }); };
	const move = (x, y) => send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
	const key = async (k, code, kc, mods = 0) => { await send('Input.dispatchKeyEvent', { type: 'rawKeyDown', key: k, code, windowsVirtualKeyCode: kc, modifiers: mods }); await send('Input.dispatchKeyEvent', { type: 'keyUp', key: k, code, windowsVirtualKeyCode: kc, modifiers: mods }); };
	return { send, ev, go, shot, click, move, key, errs, close: () => { ws.close(); p.kill(); } };
}
const center = (sel) => `(()=>{const r=document.querySelector(${JSON.stringify(sel)}).getBoundingClientRect();return [r.left+r.width/2,r.top+r.height/2]})()`;
const url = (set) => base + '/?kkew=kk-menu&kit=1' + (set ? '&set=' + encodeURIComponent(JSON.stringify(set)) : '');
const state = `(()=>{const p=document.querySelector('.kk-menu-panel');const b=p&&p.querySelector('.kk-menu-panel__box');const r=b?b.getBoundingClientRect():{};const t=document.querySelector('.kk-menu__toggle');
 const top=p&&!p.hidden?document.elementFromPoint(Math.round(r.left+r.width/2),Math.round(r.top+40)):null;
 return {inBody:!!p&&p.parentElement===document.body, hidden:!!p&&p.hidden, open:!!p&&p.classList.contains('is-open'), left:Math.round(r.left), right:Math.round(r.right), top:Math.round(r.top), w:Math.round(r.width), h:Math.round(r.height),
 exp:t&&t.getAttribute('aria-expanded'), lock:document.documentElement.classList.contains('kk-menu-lock'), focusIn:!!p&&p.contains(document.activeElement), focusToggle:document.activeElement===t,
 onTop:!!top&&p.contains(top), subs:p?p.querySelectorAll('.kk-menu-panel__sub').length:0, vw:document.documentElement.clientWidth, docW:document.documentElement.scrollWidth}})()`;

(async () => {
	fs.mkdirSync(out, { recursive: true });
	// ---------- desktop
	console.log('Desktop 1280');
	let b = await browser(1280);
	await b.go(url());
	let d = await b.ev(`(()=>{const n=document.querySelector('.kk-menu__nav'),t=document.querySelector('.kk-menu__toggle');return {nav:!!n&&getComputedStyle(n).display!=='none', items:n?n.querySelectorAll(':scope>ul>li').length:0, toggle:!!t&&getComputedStyle(t).display!=='none', css:!!document.querySelector('link[href*="kenakata-kit-menu"]'), js:!!document.querySelector('script[src*="kenakata-kit-menu"]'), ids:[...document.querySelectorAll('.kk-menu [id]')].map(e=>e.id)}})()`);
	ok(d.nav && d.items > 0, 'desktop menu shows its links in a row', d);
	ok(!d.toggle, 'menu button hidden on a computer');
	ok(d.css && d.js, 'menu CSS and JS are on the page that shows the widget');
	const [px, py] = await b.ev(center('.kk-menu__nav .menu-item-has-children > a'));
	await b.move(px, py); await sleep(400);
	d = await b.ev(`(()=>{const s=document.querySelector('.kk-menu__nav .menu-item-has-children > .sub-menu');const cs=getComputedStyle(s);const r=s.getBoundingClientRect();return {vis:cs.visibility, op:cs.opacity, top:Math.round(r.top), w:Math.round(r.width)}})()`);
	ok(d.vis === 'visible' && +d.op > 0.9 && d.w >= 200, 'drop-down opens on hover', d);
	await b.shot('desktop-hover');
	await b.move(5, 700); await sleep(400);
	d = await b.ev(`getComputedStyle(document.querySelector('.kk-menu__nav .sub-menu')).visibility`);
	ok(d === 'hidden', 'drop-down closes when the mouse leaves');
	ok(!b.errs.length, 'no JavaScript errors (desktop)', b.errs);
	b.close();

	// ---------- phone, every panel type
	for (const type of ['left', 'right', 'full', 'drop']) {
		console.log('Phone 390, panel: ' + type);
		b = await browser(390);
		const set = { panel_type: type, notice: 'Free delivery over 999', phone: '01811000000', socials: [{ icon: { value: 'fab fa-facebook-f', library: 'fa-brands' }, label: 'Facebook', link: { url: 'https://facebook.com/' } }], footer_text: '© Shop' };
		await b.go(url(set));
		// a "sticky header" on top of the page, like the one that covered the old menu
		await b.ev(`(()=>{const h=document.createElement('div');h.id='fakehdr';h.style.cssText='position:fixed;top:0;left:0;right:0;height:110px;background:#fdd;z-index:9999';document.body.appendChild(h);return 1})()`);
		d = await b.ev(state);
		ok(d.inBody && d.hidden && !d.open, 'panel waits hidden at the end of <body>', d);
		d = await b.ev(`(()=>{const n=document.querySelector('.kk-menu__nav'),t=document.querySelector('.kk-menu__toggle'),r=t.getBoundingClientRect();return {nav:getComputedStyle(n).display, tw:Math.round(r.width), th:Math.round(r.height)}})()`);
		ok(d.nav === 'none' && d.tw >= 44 && d.th >= 44, 'desktop links hidden, menu button 44×44 or bigger', d);
		await b.ev(`document.getElementById('fakehdr').style.pointerEvents='none'`);
		await b.ev(`document.querySelector('.kk-menu__toggle').click()`); await sleep(500);
		d = await b.ev(state);
		ok(d.open && !d.hidden && d.exp === 'true', 'menu button opens the panel', d);
		ok(d.onTop, 'panel is on top of the sticky header and the page', d);
		ok(d.lock, 'page behind does not scroll');
		ok(d.focusIn, 'keyboard focus moves into the panel');
		ok(d.docW <= d.vw, 'no sideways scrolling', d);
		if (type === 'left') ok(d.left === 0 && d.w > 250 && d.w < 390, 'slides in from the left edge', d);
		if (type === 'right') ok(d.right === d.vw && d.w > 250 && d.w < 390, 'slides in from the right edge', d);
		if (type === 'full') ok(d.left === 0 && d.w === d.vw && d.h >= 790, 'covers the whole screen', d);
		if (type === 'drop') ok(d.w === d.vw && d.top > 0, 'drops down below the header', d);
		ok(d.subs > 0, 'sub-menu buttons added');
		await b.shot('phone-' + type + '-open');
		// sub-menu
		await b.ev(`document.querySelector('.kk-menu-panel__sub').click()`); await sleep(200);
		d = await b.ev(`(()=>{const btn=document.querySelector('.kk-menu-panel__sub');const li=btn.parentNode;const s=li.querySelector(':scope>.sub-menu');return {open:li.classList.contains('is-sub-open'), exp:btn.getAttribute('aria-expanded'), shown:getComputedStyle(s).display!=='none', label:btn.getAttribute('aria-label')}})()`);
		ok(d.open && d.exp === 'true' && d.shown && /sub-menu/.test(d.label), 'sub-menu opens on tap', d);
		await b.shot('phone-' + type + '-sub');
		await b.ev(`document.querySelector('.kk-menu-panel__sub').click()`); await sleep(200);
		d = await b.ev(`document.querySelector('.kk-menu-panel__sub').parentNode.classList.contains('is-sub-open')`);
		ok(d === false, 'sub-menu closes on a second tap');
		// Esc
		await b.key('Escape', 'Escape', 27); await sleep(500);
		d = await b.ev(state);
		ok(!d.open && d.hidden && !d.lock && d.exp === 'false' && d.focusToggle, 'Esc closes, page scrolls again, focus back on the button', d);
		if (type === 'drop') {
			await b.ev(`document.querySelector('.kk-menu__toggle').click()`); await sleep(450);
			const [tx, ty] = await b.ev(center('.kk-menu__toggle'));
			await b.click(tx, ty); await sleep(500);
			d = await b.ev(state);
			ok(!d.open && d.hidden, 'the menu button above the drop-down closes it again (real tap)', d);
		}
		// overlay / close button
		await b.ev(`document.querySelector('.kk-menu__toggle').click()`); await sleep(450);
		if (type === 'left' || type === 'right' || type === 'drop') {
			await b.ev(`document.querySelector('.kk-menu-panel__overlay').click()`);
		} else {
			await b.ev(`document.querySelector('.kk-menu-panel__close').click()`);
		}
		await sleep(500); d = await b.ev(state);
		ok(!d.open && d.hidden && !d.lock, (type === 'full' ? '× button' : 'tap outside') + ' closes', d);
		// tab trap
		await b.ev(`document.querySelector('.kk-menu__toggle').click()`); await sleep(450);
		for (let i = 0; i < 40; i++) { await b.key('Tab', 'Tab', 9); }
		d = await b.ev(state);
		ok(d.focusIn, 'Tab key stays inside the open panel', d);
		// link tap closes
		await b.ev(`(()=>{const a=document.querySelector('.kk-menu-panel__list > li:not(.menu-item-has-children) > a');a.addEventListener('click',e=>e.preventDefault());a.click();return 1})()`); await sleep(500);
		d = await b.ev(state);
		ok(!d.open, 'tapping a link closes the panel', d);
		ok(!b.errs.length, 'no JavaScript errors', b.errs);
		b.close();
	}

	// ---------- settings: never show the button / button on all screens / no menu
	console.log('Other settings');
	b = await browser(390);
	await b.go(url({ breakpoint: 'none' }));
	d = await b.ev(`({t:!!document.querySelector('.kk-menu__toggle'), p:!!document.querySelector('.kk-menu-panel'), nav:getComputedStyle(document.querySelector('.kk-menu__nav')).display})`);
	ok(!d.t && !d.p && d.nav !== 'none', '"Never" keeps the desktop menu on a phone, no button, no panel', d);
	b.close();
	b = await browser(1280);
	await b.go(url({ breakpoint: 'all', panel_type: 'right' }));
	d = await b.ev(`({t:getComputedStyle(document.querySelector('.kk-menu__toggle')).display, nav:getComputedStyle(document.querySelector('.kk-menu__nav')).display})`);
	ok(d.t !== 'none' && d.nav === 'none', '"All screens" shows the button on a computer', d);
	await b.ev(`document.querySelector('.kk-menu__toggle').click()`); await sleep(450);
	await b.shot('desktop-panel-right');
	d = await b.ev(state);
	ok(d.open && d.right === d.vw && d.w <= 360, 'side panel keeps its width on a computer', d);
	b.close();
	b = await browser(390);
	await b.go(url({ menu: '999999' }));
	d = await b.ev(`({m:!!document.querySelector('.kk-menu'), html:document.querySelector('.kkew-case').innerText.length})`);
	ok(!d.m, 'a deleted menu shows nothing to visitors (no broken widget)', d);
	ok(!b.errs.length, 'no JavaScript errors', b.errs);
	b.close();
	console.log(`\nRESULT: ${pass} passed, ${fail} failed`);
	process.exit(fail ? 1 : 0);
})().catch((e) => { console.error(e); process.exit(2); });
