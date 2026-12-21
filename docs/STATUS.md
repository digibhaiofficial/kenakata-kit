# Kenakata Kit — project status (read this first)

Last updated: 22 Dec 2026 · current version **3.38.3** (changes since 3.30: section 8; every version: `kenakata-kit/readme.txt`).
**Pause:** the owner stops all work on 16 Dec 2026 for 2–3 months or longer. To resume: this file, then `../CLAUDE.md`, then run the tests in section 3 before changing anything.
Owner: DigiBhai.com (talks Bengali; is not a programmer). Kenakata Kit is a stand-alone product sold to any
Bangladeshi WooCommerce shop; it belongs to no particular website. Docs index: `README.md` in this folder.

## 0. Resume here (after the pause)
1. Read this file, then `../CLAUDE.md`. The day-by-day log of the last work day is on the owner's PC:
   `D:\kenakata-kit\docs-handover\` and `D:\kenakata-kit\Final-Report-2026-12\` (neither is in git).
2. State on 22 Dec 2026: 3.38.3 is released and runs on the owner's live shops. No known bug on current WooCommerce (one on WooCommerce 8.9: section 6, item 5). Nothing half-done.
3. First checks: `git pull`; compare WordPress, WooCommerce and Elementor versions with "Tested up to" in `readme.txt`;
   run the three tests of section 3 (`node dev/lint.js`, `dev/ci/smoke.sh`, `node dev/e2e-dashboard.js`) before any change.
4. Then look at the open items (section 6) and ask the owner what he wants next (roadmap: section 7).
5. To ship a change: bump the version in both places in `kenakata-kit/kenakata-kit.php`, changelog in `readme.txt`,
   Bengali texts in `dev/i18n/`, all tests green, `git tag vX.Y.Z`, push (or the owner double-clicks
   `D:\kenakata-kit\PUSH-TO-GITHUB.bat`), update the owner's shops, check them live without placing an order.
6. To check a live shop again, ask the owner for access first (section 4).

## 1. What this is
A WordPress + WooCommerce plugin for Bangladeshi online shops: "everything for selling and orders" in one
plugin, in English and Bengali. Free features for every shop; Pro features need a license key sold by DigiBhai.

| Area | What exists (module file in `kenakata-kit/includes/`) |
|---|---|
| Selling | Buy Now (`buy-now.php`), simple checkout with inside/outside Dhaka charges and optional district → thana (`checkout.php`, `data/bd-thanas.php`), free-delivery bar (`free-delivery.php`), side cart + mobile bottom bar (`bottom-bar.php`), thank-you page and order tracking by phone (`orders.php`), incomplete orders — Pro (`incomplete.php`) |
| Fake orders | 11-digit phone check, repeat number/IP limits, cart-bot guard (`cart-guard.php`, `order-guard.php`), courier success ratio via BD Courier (`courier-core.php`), Cloudflare Turnstile, blocked-numbers shield (`shield.php`) |
| Orders & courier | Courier booking Steadfast / Pathao / RedX / eCourier, bulk send, manual "Sync status" button (no background sync — owner's decision), courier log (`courier*.php`, Pro); invoice and label printing (`print.php`); bKash / Nagad / Rocket / Upay by hand with TrxID + screenshot, advance payment (`manual-pay.php`); ready WhatsApp/email messages per order (`messaging.php`) |
| Store dashboard (Pro) | `/dashboard`: orders, products incl. products with options, stock, customers, sales report, Bengali, mobile (`store-dashboard.php`, `store-dashboard-api.php`, `assets/store-dashboard.js`) |
| Product & design | Product cards, brand/category carousels and cards, variation buttons, photo reviews, Q&A, wishlist, live search, 15+ Elementor widgets (`product-card.php`, `products.php`, `variations.php`, `reviews.php`, `qa.php`, `wishlist.php`, `search.php`, `elementor/`) |
| Customer | Login popup, My Account, WhatsApp / call buttons (`account.php`, `my-account.php`, `extras.php`) |
| Site | Security (login limits, XML-RPC off…), Speed & health switches, bot/AI-crawler control, cron health (`security.php`, `speed.php`, `cron-health.php`) |
| SEO | Term intro `[kk_term_intro]` (`terms.php`), "SEO & Google" tab: delivery/returns in product schema, live price answer `[kk_price_faq]` (`seo-extras.php`) |
| Platform | License (`license.php`), signed updates from GitHub releases (`updater.php`), settings schema (`settings-schema.php`), admin (`admin.php`), Bengali `.po/.mo` (`languages/`), user guide (`docs/index.html`) |

Free vs Pro: Pro = `kk_pro_modules()` in `kenakata-kit.php` (courier, incomplete, store-dashboard). Changelog of
every version: `kenakata-kit/readme.txt`.

## 2. Where everything lives
| Thing | Where |
|---|---|
| Plugin source (single source of truth) | GitHub `digibhaiofficial/kenakata-kit` (public). Owner's PC: `D:\kenakata-kit\kenakata-kit\` (a clone) |
| Releases (zip + signature) | GitHub Releases of that repo, built by `.github/workflows/release.yml` when a tag `vX.Y.Z` is pushed |
| License key panel | `license-panel/index.html`, published by GitHub Pages: https://digibhaiofficial.github.io/kenakata-kit/ (holds no secret) |
| Cancelled keys | `revoked.json` in this repo (sites read it daily) |
| Signing key for licenses (encrypted), customer ledger, business handoff | private repo `digibhaiofficial/kenakata-license-panel` (`kk-vault.json`, `customers.json`, `HANDOFF.md`). PC: `D:\kenakata-kit\kenakata-license-panel\` |
| Release-signing secret for GitHub Actions | GitHub repo secret (set by the owner). Copies on the PC in `D:\kenakata-kit\secrets\` — never commit, never print |
| Owner guide for the PC folder | `D:\kenakata-kit\00-START-HERE.md` (copy: `docs/OWNER-GUIDE-bn.md`) |
| Marketing material (logos, icons, banners) | `D:\kenakata-kit\media\` on the owner's PC (not in git) |

## 3. How work is done
- Code rules, tests and the release steps: `../CLAUDE.md` (also valid for other AI agents; `../AGENTS.md` points there).
- Tests (all pass on 3.38.0, 15 Dec 2026, WordPress 7.2 + WooCommerce 11.3.2, PHP 8.3): `node dev/lint.js` → 59 PHP + 14 JS
  files, 0 errors · `dev/ci/smoke.sh` on real WordPress + WooCommerce (SQLite or MySQL), including the shop browser test
  `dev/e2e-shop.js` and a size budget → 241 passed, 0 failed · `node dev/e2e-dashboard.js` → 70 passed, 0 failed (it can
  fail a few checks when run right after the smoke test on a busy machine: run it again) · Elementor widgets without
  Elementor: `dev/elementor-test/` (README there; report `docs/reports/ELEMENTOR-WIDGETS-TEST-2026-11-30.md`). GitHub runs
  lint + smoke on PHP 7.4 and 8.3 on every push.
- Running the smoke test without wordpress.org (only GitHub reachable): clone `WordPress/WordPress` (tag) and
  `WordPress/sqlite-database-integration`, download `woocommerce.zip` from WooCommerce's GitHub releases, then set
  `LOCAL_WP`, `LOCAL_WC_ZIP` and `LOCAL_SQLITE=<clone>/packages/plugin-sqlite-database-integration`.
- WordPress 7.2's default theme (Ipsum) uses block style variations, and WordPress's own `block-style-variation-styles`
  needs `wp-block-library`. So "Block editor styles only where blocks are used" cannot remove that file there: expected,
  not a bug. The smoke test uses Twenty Twenty-Five for that check.
- Release = commit + tag → push (by the AI directly when the Claude GitHub App is installed, otherwise the owner
  double-clicks `D:\kenakata-kit\PUSH-TO-GITHUB.bat`) → GitHub builds and signs the zip → shops see "Update
  available" (checked every 6 h, or License → "Check for updates now" (or Dashboard → Updates → Check again)). Details: `RELEASE-AND-UPDATES.md`.
- Never give the owner a zip to upload; never put site-specific code in the plugin; new features start switched off.

## 4. Testing on a real shop
After every release, update the plugin on a test shop the owner chooses (Dashboard → Updates) and check it there
with real data. Treat any shop's data carefully: never delete content, never place real orders. Site access
(Application Passwords, MCP connectors) is kept by the owner — never in a repo, a doc or a chat.

## 5. Owner decisions (keep)
- Every feature has its own on/off switch; if a feature risks breaking a site or conflicting, leave it out.
- Never force the shop owner to pay for an outside service; SMS/OTP only optional.
- Courier: no background auto-sync — "Send to courier" sends, "Sync" fetches status.
- Variations: owner types any option name and values; earlier names are suggested.
- Not in the kit: page cache/Redis, SEO plugin replacement, backups, page builder, full funnel builder, official
  bKash/Nagad API (manual TrxID instead), SMTP.
- District → thana: separate switch, off by default.

## 6. Known open items (not bugs — all tests pass)
Done in 3.29–3.30: main stylesheet 61 → 37 KB (feature styles only when switched on, slider and brand/category
card styles only where shown; screenshots identical to before); browser tests for cards,
wishlist, side cart, search, login popup, Q&A, reviews and phone layout; size budget in the tests; Bengali checked
(2,311 texts, none missing); "could not be reactivated" explained in the Updates box; plain-permalink address fix.
Still open (small improvements, no new features):
1. Main stylesheet 31 KB (goal was 15 KB): what is left (product cards, side cart, variation buttons, free-delivery
   bar, form fields) is used on almost every shop page; splitting more saves little and risks unstyled parts in
   AJAX-loaded content (quick views, side cart). The main script (36 KB, 11 KB compressed) is deferred; splitting it
   needs a shared-helper refactor — judged not worth the risk now.
2. Elementor panel: the "Kenakata Kit" category is listed last; Elementor has no public API to move it (search
   "kenakata" finds every widget).
3. Cart page "Proceed to checkout" button follows the theme/WooCommerce colour, not the plugin's primary colour —
   owner to decide.
4. Store dashboard cannot yet create orders, refunds or coupons (counts as a new feature: discuss first).
5. CI (15 Dec 2026): PHP 8.3 + latest WordPress/WooCommerce 241 passed, 0 failed. PHP 7.4 + WP 6.4 + WooCommerce 8.9.3: 240 passed, 1 failed:
   "Faster Buy Now: product page Buy Now lands on the checkout" stays on the product page (card Buy Now works). Faster Buy Now
   is off by default and the owner's shops run WooCommerce 11.3, where it passes. Look at this first when work resumes
   (reproduce with WC_VERSION=8.9.3). (The plain-permalink clean-address bug was fixed in 3.38.3.)

## 7. Roadmap (not started — discuss with the owner before building)
- Marketing: Meta Pixel + Conversions API, GA4, GTM, TikTok; one light product feed for Google and Facebook
  (would let shops remove Site Kit, Google for WooCommerce, Facebook for WooCommerce).
- More sales: checkout order bump, "bought together", next-order coupon on the thank-you page.
- Optional SMS gateway module (any Bangladeshi HTTP API) and OTP only for risky orders.
- Dashboard 2: new-order notifications, PWA, change log, Owner/Manager/Packer roles, create orders from the dashboard.
The older detailed research (market comparison, plugin removal plan): Claude artifact "Kenakata Kit: মাস্টার প্লান".

## 8. What changed in 3.31–3.38
| Version | Main changes |
|---|---|
| 3.31.0 | Elementor widgets reviewed on computer, tablet and phone; editor previews look like the live page; bigger tap areas |
| 3.32.0–3.32.3 | Editor styles fixed, buttons keep their shape under any theme, main stylesheet 36 → 31 KB, update-list fix, phone tap areas |
| 3.33.0 | New widget "Menu (desktop + mobile)"; Google-Extended moved to the AI answer engines switch; robots.txt clean-up |
| 3.34.0 | Table of contents for long product descriptions and posts (off by default) |
| 3.35.0 | Sale badge follows the badge colours; "Keep text readable" (off by default); contrast warning in settings |
| 3.36.0–3.36.1 | Elementor header keeps its widgets after a plugin update; white logo visible on the store dashboard; old prices at full strength; "Underline links in text" (off by default) |
| 3.37.0 | "Faster Buy Now" (off by default): checkout opens directly and adds the product, one request instead of two |
| 3.38.0 | Spinner on buttons that wait for the server |
| 3.38.1 | Fix: bKash/Nagad payment screenshots named .JPG, .jpeg or .PNG are kept with the order again |
| 3.38.2 | PHP 8.4 ready (no deprecated parameter form); tested up to WooCommerce 11.3 and Elementor 4.4. CI green again on the latest WordPress (WP-CLI 3.0 needs `--context=cli`) |
| 3.38.3 | My account (logged out, desktop): WooCommerce clearfix pseudo-elements no longer become empty grid cells; Q&A site-wide hourly cap (60); Faster Buy Now clean address keeps ?page_id; tested up to WP 7.2; GitHub Actions checkout/setup-node v5 (Node 24) |

Not released yet (no version bump needed, goes out with the next version): readme "Tested up to: 7.2", the smoke-test theme
fix above, and these documents (settings reference regenerated from the 3.38.0 code, features list completed).
