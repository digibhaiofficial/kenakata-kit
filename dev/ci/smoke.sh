#!/usr/bin/env bash
# Real WordPress + WooCommerce + Kenakata Kit, then the important paths. Used by .github/workflows/wp-test.yml.
# Needs: php, wp-cli, a MySQL server on 127.0.0.1 (root/root, database "wp"), curl.
set -u
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
WP=/tmp/wp
URL=http://localhost:8080
JAR=/tmp/cookies.txt
FAILS=0
PASSES=0
ok()   { PASSES=$((PASSES+1)); echo "  ✓ $1"; }
bad()  { FAILS=$((FAILS+1));  echo "  ✗ $1"; }
check(){ if eval "$2"; then ok "$1"; else bad "$1"; fi; }
# --context=cli: WP-CLI 3.0 loads the admin for plugin commands by default ("auto"); a redirect on admin_init (WooCommerce
# after activation) then ends the command and the rest of the test runs without Kenakata Kit (CI red since 10 Dec 2026).
wpc()  { wp --path="$WP" --allow-root --context=cli "$@"; }

echo "== Install WordPress ${WP_VERSION:-latest} + WooCommerce ${WC_VERSION:-latest}"
# Local mode (no MySQL, no wordpress.org): LOCAL_WP=<WordPress folder> LOCAL_WC_ZIP=<woocommerce.zip>
# LOCAL_SQLITE=<sqlite-database-integration plugin folder> runs the same test on SQLite.
rm -rf "$WP"; mkdir -p "$WP"
if [ -n "${LOCAL_WP:-}" ]; then
	cp -r "$LOCAL_WP/." "$WP/" && rm -rf "$WP/.git"
	cp -rL "$LOCAL_SQLITE" "$WP/wp-content/plugins/sqlite-database-integration"
	sed "s#{SQLITE_IMPLEMENTATION_FOLDER_PATH}#$WP/wp-content/plugins/sqlite-database-integration#; s#{SQLITE_PLUGIN}#sqlite-database-integration/load.php#" "$LOCAL_SQLITE/db.copy" > "$WP/wp-content/db.php"
else
	wpc core download --version="${WP_VERSION:-latest}" --quiet || exit 1
fi
wpc config create --dbname=wp --dbuser=root --dbpass=root --dbhost=127.0.0.1 --skip-check --quiet --extra-php <<'PHP' || exit 1
define( 'WP_DEBUG', true );
define( 'WP_DEBUG_LOG', true );
define( 'WP_DEBUG_DISPLAY', false );
define( 'DISABLE_WP_CRON', false );
if ( file_exists( '/tmp/kk-test-pub.php' ) ) { require '/tmp/kk-test-pub.php'; }
PHP

# A test signing key, so license keys can be made here (the real private key never leaves the owner's panel).
php -r '
$kp  = sodium_crypto_sign_keypair();
file_put_contents("/tmp/kk-test-secret", base64_encode(sodium_crypto_sign_secretkey($kp)));
file_put_contents("/tmp/kk-test-pub.php", "<?php define( \"KK_LICENSE_PUBKEY\", \"" . base64_encode(sodium_crypto_sign_publickey($kp)) . "\" );\n");
' || exit 1
mkkey() { # mkkey domain → a signed key for that domain
	php -r '
	$sk = base64_decode(file_get_contents("/tmp/kk-test-secret"));
	$b  = function ($s) { return rtrim(strtr(base64_encode($s), "+/", "-_"), "="); };
	$p  = $b(json_encode(array("v" => 1, "id" => "T-1", "d" => array($argv[1]), "p" => "pro", "e" => 0, "i" => time())));
	echo "KK1." . $p . "." . $b(sodium_crypto_sign_detached($p, $sk));
	' "$1"
}

wpc core install --url="$URL" --title="KK test" --admin_user=admin --admin_password=admin-pass-123 --admin_email=ci@example.com --skip-email --quiet || exit 1
if [ -n "${LOCAL_WC_ZIP:-}" ]; then
	wpc plugin install "$LOCAL_WC_ZIP" --activate --quiet || exit 1
else
	wpc plugin install woocommerce $( [ "${WC_VERSION:-latest}" != latest ] && echo "--version=$WC_VERSION" ) --activate --quiet || exit 1
fi
cp -r "$REPO/kenakata-kit" "$WP/wp-content/plugins/kenakata-kit"
wpc plugin activate kenakata-kit || exit 1
wpc wc tool run install_pages --user=1 >/dev/null 2>&1 || true
wpc option update woocommerce_coming_soon no >/dev/null 2>&1 || true
# Classic checkout and cart (what Kenakata Kit's checkout builds on; new WooCommerce makes block pages)
wpc post update "$(wpc option get woocommerce_checkout_page_id)" --post_content='[woocommerce_checkout]' >/dev/null
wpc post update "$(wpc option get woocommerce_cart_page_id)" --post_content='[woocommerce_cart]' >/dev/null
PID=$(wpc wc product create --user=1 --name="Test Saree" --regular_price=1500 --porcelain)
wpc post create --post_type=page --post_status=publish --post_title=Track --post_content='[kk_order_tracking]' --porcelain >/dev/null
CARDS=$(wpc post create --post_type=page --post_status=publish --post_title=Cards --post_content='[kk_products limit="4"]' --porcelain)
echo "product $PID"

php -S localhost:8080 -t "$WP" > /tmp/server.log 2>&1 &
SERVER=$!
trap 'kill $SERVER 2>/dev/null' EXIT
sleep 2

clean() { ! grep -qE "Fatal error|Parse error|Warning:|Notice:|Deprecated:|There has been a critical error" "$1"; }
get() { curl -s -o /tmp/body -w "%{http_code}" -b "$JAR" -c "$JAR" "$@"; }

echo "== Shop pages (visitor)"
for path in "/" "/?post_type=product" "/?p=$PID" "/?page_id=$(wpc option get woocommerce_cart_page_id)" "/?page_id=$(wpc option get woocommerce_checkout_page_id)" "/?page_id=$(wpc option get woocommerce_myaccount_page_id)" "/?pagename=track&kk_phone=01712345678"; do
	code=$(curl -sL -o /tmp/body -w "%{http_code}" "$URL$path")
	check "GET $path → $code, no PHP errors" '[ "$code" = 200 ] && clean /tmp/body'
done
check "product cards have instant Add to cart + Buy Now" 'curl -sL "$URL/?page_id=$CARDS" | grep -q "data-kk-add" && curl -sL "$URL/?page_id=$CARDS" | grep -q "data-kk-buy"'
check "card images say how wide a card is (sizes from columns), first card not forced to high priority off the shop" 'curl -sL "$URL/?page_id=$CARDS" | grep -o "<img[^>]*kk-pcard__img[^>]*>" > /tmp/cards.img; grep -q "sizes=\"[^\"]*(max-width: 767px)" /tmp/cards.img && ! grep -q "fetchpriority=\"high\"" /tmp/cards.img'
check "robots.txt blocks add-to-cart links for bots" 'curl -s "$URL/?robots=1" | grep -qi "add-to-cart"'

echo "== Add to cart"
code=$(curl -s -o /dev/null -w "%{http_code}" "$URL/?add-to-cart=$PID")
check "bot GET ?add-to-cart without referrer is redirected (302), nothing added → $code" '[ "$code" = 302 ]'
rm -f /tmp/c1; curl -s -o /tmp/body -c /tmp/c1 -X POST -d "product_id=$PID&quantity=1" "$URL/?wc-ajax=kk_add"
check "kk_add (instant add) returns fragments" 'grep -q "fragments" /tmp/body'
check "kk_add sets the cart cookie" 'grep -q woocommerce_items_in_cart /tmp/c1'
curl -s -o /tmp/body -X POST -d "product_id=$PID&quantity=1&buy=1" "$URL/?wc-ajax=kk_add"
check "Buy Now (kk_add buy=1) answers with the checkout address" 'grep -q "redirect" /tmp/body'
# Faster Buy Now (3.37.0): GET checkout?kk_buy_now= adds and renders the checkout in the same request.
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["buynow_fast"] = 1; kk_update_settings( $s );' >/dev/null
COP=$(wpc option get woocommerce_checkout_page_id)
rm -f /tmp/c3
code=$(curl -s -o /tmp/body -w "%{http_code}" -b /tmp/c3 -c /tmp/c3 -e "$URL/" "$URL/?page_id=$COP&kk_buy_now=$PID&quantity=1")
check "Faster Buy Now: checkout renders directly (no redirect) with the product in the cart" '[ "$code" = "200" ] && grep -q "history.replaceState" /tmp/body && grep -q "woocommerce_items_in_cart" /tmp/c3 && grep -q "form[^>]*checkout" /tmp/body'
code=$(curl -s -o /dev/null -w "%{http_code}" -b /tmp/c3 -c /tmp/c3 -e "$URL/" "$URL/?page_id=$COP&kk_buy_now=$PID&quantity=1")
check "Faster Buy Now: a reload keeps working (already in cart)" '[ "$code" = "200" ]'
code=$(curl -s -o /dev/null -w "%{http_code}" "$URL/?page_id=$COP&kk_buy_now=$PID")
check "Faster Buy Now: checkout link from outside the shop goes to the product page (bot guard)" '[ "$code" = "302" ]'
code=$(curl -s -o /dev/null -w "%{http_code}" -e "$URL/" "$URL/?page_id=$CARDS&kk_buy_now=$PID")
check "Faster Buy Now: a Buy Now link to another page still redirects to the checkout" '[ "$code" = "302" ]'
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["buynow_fast"] = 0; kk_update_settings( $s );' >/dev/null
code=$(curl -s -o /dev/null -w "%{http_code}" "$URL/?wc-ajax=kk_add")
check "kk_add refuses GET (405) → $code" '[ "$code" = 405 ]'
check "live search REST answers" 'curl -s "$URL/?rest_route=/kenakata/v1/search&q=Saree" | grep -q "Saree"'
wpc eval 'foreach ( array( array( "Hums Herbal Oil", "", "Nice box" ), array( "Zinc Cream 30g", "", "Use ms twice a day" ), array( "MS Contin 30 mg Tablet", "", "" ), array( "Acne Gel & Wash", "MS-100", "" ) ) as $d ) { $p = new WC_Product_Simple(); $p->set_name( $d[0] ); $p->set_regular_price( 100 ); $p->set_description( $d[2] ); if ( $d[1] ) { $p->set_sku( $d[1] ); } $p->save(); }' >/dev/null
SR=$(curl -s "$URL/?rest_route=/kenakata/v1/search&q=ms" | php -r '$j = json_decode( stream_get_contents( STDIN ), true ); echo implode( "|", array_column( $j["items"], "name" ) );')
check "live search: name that starts with the word comes first, then a word inside a name, SKU, description ($SR)" 'IFS="|" read -r a b <<< "$SR"; [ "$a" = "MS Contin 30 mg Tablet" ] && echo "$SR" | grep -q "Acne Gel & Wash" && echo "$SR" | grep -q "Zinc Cream" && [ "$(echo "$SR" | tr "|" "\n" | grep -n "Zinc Cream" | cut -d: -f1)" -gt "$(echo "$SR" | tr "|" "\n" | grep -n "Hums" | cut -d: -f1)" ]'
SR2=$(curl -s "$URL/?rest_route=/kenakata/v1/search&q=contin%20mg" | php -r '$j = json_decode( stream_get_contents( STDIN ), true ); echo $j["items"][0]["name"] ?? "";')
check "live search: every word counts, any order ($SR2)" '[ "$SR2" = "MS Contin 30 mg Tablet" ]'

echo "== Admin"
rm -f "$JAR"
curl -s -o /dev/null -c "$JAR" "$URL/wp-login.php"
curl -s -o /dev/null -b "$JAR" -c "$JAR" -d "log=admin&pwd=admin-pass-123&wp-submit=Log+In&testcookie=1&redirect_to=$URL/wp-admin/" "$URL/wp-login.php"
get -L "$URL/wp-admin/" >/dev/null  # WooCommerce may send the first admin visit to its setup screen
code=$(get "$URL/wp-admin/profile.php")
check "admin login works → $code" '[ "$code" = 200 ]'
for tab in $(wpc eval 'echo implode( " ", array_keys( kk_tabs() ) );'); do
	code=$(get "$URL/wp-admin/admin.php?page=kenakata-kit&tab=$tab")
	check "settings tab $tab → $code, no PHP errors" '[ "$code" = 200 ] && clean /tmp/body && grep -q "kk-" /tmp/body'
done
code=$(get "$URL/wp-admin/edit.php?post_type=shop_order"); code2=$(get "$URL/wp-admin/admin.php?page=wc-orders")
check "WooCommerce orders list opens (classic $code / HPOS $code2)" '[ "$code" = 200 ] || [ "$code2" = 200 ]'

echo "== License"
NONCE=$(curl -s -b "$JAR" "$URL/wp-admin/admin.php?page=kenakata-kit&tab=license" | grep -oP 'name="_wpnonce" value="\K[0-9a-f]+' | head -1)
post_key() { curl -s -o /dev/null -w "%{redirect_url}" -b "$JAR" -c "$JAR" --data-urlencode "kk_license_key=$1" -d "action=kk_license_save&_wpnonce=$NONCE&_wp_http_referer=/" "$URL/wp-admin/admin-post.php"; }
r=$(post_key "$(mkkey screenshaper.com)")
check "key for another domain is refused (license-bad, code domain)" 'echo "$r" | grep -q "kk_msg=license-bad" && echo "$r" | grep -q "kk_code=domain"'
check "…and it was NOT saved" '[ -z "$(wpc option get kk_license_key 2>/dev/null)" ]'
r=$(post_key "KK1.garbage.key")
check "broken key is refused (format)" 'echo "$r" | grep -q "kk_code=format"'
r=$(post_key "$(mkkey localhost)")
check "key for this site is saved (license-saved)" 'echo "$r" | grep -q "kk_msg=license-saved"'
get "$URL/wp-admin/admin.php?page=kenakata-kit&tab=license" >/dev/null
check "header shows Pro activated" 'grep -q "Pro activated" /tmp/body'

echo "== Update box and courier log"
wpc eval 'set_site_transient( "kk_update_latest", array( "v" => "99.0.0", "zip" => "https://github.com/x/y/releases/download/v99.0.0/kenakata-kit-99.0.0.zip", "url" => "https://github.com/x/y/releases/tag/v99.0.0", "notes" => "", "published" => "" ), 600 );'
get "$URL/wp-admin/admin.php?page=kenakata-kit&tab=license" >/dev/null
check "Kenakata Kit screens show 'new version is ready' with Update now + Download" 'grep -q "kk-update-notice" /tmp/body && grep -q "upgrade-plugin" /tmp/body && grep -q "kenakata-kit-99.0.0.zip" /tmp/body'
get "$URL/wp-admin/index.php" >/dev/null
check "…and the WordPress Dashboard too" 'grep -q "kk-update-notice" /tmp/body'
up=$(wpc eval '$f = plugin_basename( KK_FILE ); $t = new stdClass(); $t->checked = array( $f => "3.0.0" ); $t->response = array(); $a = apply_filters( "pre_set_site_transient_update_plugins", $t ); $t2 = new stdClass(); $t2->checked = array( $f => "99.0.0" ); $t2->response = array( $f => (object) array( "new_version" => "99.0.0" ) ); $t2->no_update = array(); $b = apply_filters( "pre_set_site_transient_update_plugins", $t2 ); echo ( isset( $a->response[ $f ] ) && ! empty( $a->response[ $f ]->icons ) && $a->response[ $f ]->tested ? "offer" : "none" ), "|", isset( $b->response[ $f ] ) ? "stale" : "clean";')
check "update offered with icon + tested version; not offered again once the new files are on disk ($up)" '[ "$up" = "offer|clean" ]'
rd=$(wpc eval '$f = plugin_basename( KK_FILE ); $t = new stdClass(); $t->last_checked = time(); $t->checked = array( $f => KK_VERSION ); $t->response = array(); $t->no_update = array( $f => (object) array() ); update_option( "_site_transient_update_plugins", $t, false ); /* stored as WordPress would have, without our filter */ $r = get_site_transient( "update_plugins" ); echo isset( $r->response[ $f ] ) && "99.0.0" === $r->response[ $f ]->new_version && ! isset( $r->no_update[ $f ] ) ? "listed" : "missing";')
check "3.32.1: a newer version we know about is in WordPress's update list even before WordPress checks again ($rd)" '[ "$rd" = "listed" ]'
wpc eval 'delete_site_transient( "kk_update_latest" );'
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["courier_pathao_on"] = 1; $s["courier_pathao_store_id"] = "1"; kk_update_settings( $s ); foreach ( array( "client_id", "client_secret", "username", "password" ) as $k ) { kk_courier_save_secret( "courier_pathao_" . $k, "ci-" . $k ); }'
RN=$(curl -s -b "$JAR" "$URL/wp-admin/admin-ajax.php?action=rest-nonce")
curl -s -o /tmp/body -b "$JAR" -H "X-WP-Nonce: $RN" -X POST "$URL/?rest_route=/kenakata/v1/courier/test&target=pathao"
check "Pathao test with wrong keys gives a clear message: $(head -c 160 /tmp/body)" 'grep -q "message" /tmp/body && ! grep -q "critical error" /tmp/body'
get "$URL/wp-admin/admin.php?page=kenakata-kit&tab=courier" >/dev/null
check "courier log lists the call (no secrets in it)" 'grep -q "kk-clog" /tmp/body && grep -q "issue-token" /tmp/body && ! grep -q "ci-password" /tmp/body'

echo "== Internals"
out=$(wpc eval '
$r = array();
$r[] = "01712345678" === kk_normalize_phone( "০১৭১২৩৪৫৬৭৮" ) ? "ok bengali digits" : "BAD bengali digits";
$r[] = "01712345678" === kk_normalize_phone( "+880 1712-345678" ) ? "ok +880 phone" : "BAD +880 phone";
$a = kk_lock( "ci", 30 ); $b = kk_lock( "ci", 30 ); kk_unlock( "ci" ); $c = kk_lock( "ci", 30 ); kk_unlock( "ci" );
$r[] = ( $a && ! $b && $c ) ? "ok lock" : "BAD lock";
$r[] = false !== strpos( kk_courier_track_link( "steadfast", "AB12" ), "/t/AB12" ) ? "ok track link" : "BAD track link";
$p = kk_courier_pick_sanitize( array( "redx" => array( "on" => 1, "link" => "javascript:alert(1)" ), "xyz" => array( "on" => 1 ), "sa" => array( "link" => "x" ) ) );
$r[] = ( array( "redx" => "" ) === $p ) ? "ok courier pick sanitize" : "BAD courier pick sanitize";
$r[] = isset( kk_couriers()["steadfast"] ) ? "ok default couriers" : "BAD default couriers";
$r[] = "domain" === kk_license_check( "x", "a.com" )["code"] || "format" === kk_license_check( "x", "a.com" )["code"] ? "ok license check" : "BAD license check";
$r[] = function_exists( "kk_asset" ) && false !== strpos( kk_asset( "kenakata-kit.js" ), ".min.js" ) ? "ok minified asset" : "BAD minified asset";
$r[] = kk_is_pro() ? "ok pro on" : "BAD pro on";
echo implode( "\n", $r );
')
while IFS= read -r line; do case "$line" in ok*) ok "${line#ok }";; *) bad "$line";; esac; done <<< "$out"

echo "== Saving settings through the form"
FORM=$(curl -s -b "$JAR" "$URL/wp-admin/admin.php?page=kenakata-kit&tab=tracking")
ON=kk_settings_group
SN=$(echo "$FORM" | grep -oP 'name="_wpnonce" value="\K[0-9a-f]+' | head -1)
code=$(curl -s -o /dev/null -w "%{http_code}" -b "$JAR" -d "option_page=$ON&action=update&_wpnonce=$SN&_wp_http_referer=/wp-admin/admin.php%3Fpage%3Dkenakata-kit%26tab%3Dtracking&kk_settings[__tab]=tracking&kk_settings[tr_courier_pick][redx][on]=1&kk_settings[tr_courier_pick][sundarban][on]=1&kk_settings[tr_courier_pick][sundarban][link]=https://example.com/t/{id}" "$URL/wp-admin/options.php")
check "tracking tab saves (→ $code)" '[ "$code" = 302 ]'
out=$(wpc eval 'echo kk_opt("tr_courier_pick"), "|", kk_courier_track_link("sundarban","X9"), "|", implode(",", array_keys(kk_couriers()));')
check "courier tick list saved: $out" 'echo "$out" | grep -q "https://example.com/t/X9" && ! echo "$out" | grep -q "steadfast"'
code=$(curl -s -o /dev/null -w "%{http_code}" -b "$JAR" -d "option_page=$ON&action=update&_wpnonce=$SN&kk_settings[tr_courier_pick][steadfast][on]=1" "$URL/wp-admin/options.php")
check "a form post without its tab changes nothing" 'wpc eval "echo kk_opt(\"tr_courier_pick\");" | grep -vq steadfast'

echo "== Incomplete order → Make order (with the delivery charge the customer saw)"
wpc option update woocommerce_default_country "BD:BD-13" >/dev/null
wpc wc shipping_zone_method create 0 --method_id=flat_rate --settings='{"cost":"60"}' --user=1 >/dev/null 2>&1 || true
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["incomplete_enable"] = 1; kk_update_settings( $s );'
rm -f /tmp/c2
curl -s -o /dev/null -b /tmp/c2 -c /tmp/c2 -X POST -d "product_id=$PID&quantity=2" "$URL/?wc-ajax=kk_add"
curl -sL -o /dev/null -b /tmp/c2 -c /tmp/c2 "$URL/?page_id=$(wpc option get woocommerce_checkout_page_id)"
curl -s -o /tmp/body -b /tmp/c2 -c /tmp/c2 -H "Content-Type: application/json" -d '{"phone":"০১৭১২৩৪৫৬৭৮","name":"Test Buyer","address":"House 1, Road 2, Mirpur 10","city":"Dhaka"}' "$URL/?rest_route=/kenakata/v1/incomplete"
check "checkout left half-way is saved (Bengali-digit phone)" 'grep -q "\"ok\":true" /tmp/body'
curl -s -o /tmp/body2 -H "Content-Type: application/json" -d '{"phone":"01712345678","name":"Someone Else","address":"Fake road"}' "$URL/?rest_route=/kenakata/v1/incomplete"
IC=$(wpc eval 'global $wpdb; echo (int) $wpdb->get_var( "SELECT id FROM {$wpdb->prefix}kk_incomplete ORDER BY id DESC LIMIT 1" );')
NAME=$(wpc eval 'global $wpdb; echo $wpdb->get_var( "SELECT name FROM {$wpdb->prefix}kk_incomplete WHERE id = '"$IC"'" );')
check "another visitor with the same phone cannot overwrite it (name: $NAME)" '[ "$NAME" = "Test Buyer" ]'
RN=$(curl -s -b "$JAR" "$URL/wp-admin/admin-ajax.php?action=rest-nonce")
curl -s -o /tmp/body -b "$JAR" -H "X-WP-Nonce: $RN" -X POST "$URL/?rest_route=/kenakata/v1/sd/incomplete/$IC/order"
OID=$(grep -oP '"order_id":\K[0-9]+' /tmp/body | head -1)
out=$(wpc eval '$o = wc_get_order( '"${OID:-0}"' ); echo $o ? $o->get_shipping_total() . "|" . $o->get_total() : "none";')
check "Make order adds the delivery charge (shipping|total = $out)" '[ "${out%%|*}" = "60" ] || [ "${out%%|*}" = "60.00" ]'
code=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$URL/?rest_route=/kenakata/v1/sd/incomplete/$IC/order")
check "store-dashboard API refuses visitors ($code)" '[ "$code" = 401 ] || [ "$code" = 403 ]'

echo "== Store dashboard API"
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["sd_enable"] = 1; kk_update_settings( $s );'
code=$(curl -s -o /tmp/body -w "%{http_code}" -b "$JAR" -H "X-WP-Nonce: $RN" "$URL/?rest_route=/kenakata/v1/sd/report/cod")
check "store dashboard report answers ($code)" '[ "$code" = 200 ] && ! grep -q "rest_no_route" /tmp/body'
code=$(curl -sL -o /tmp/body -w "%{http_code}" -b "$JAR" "$URL/dashboard/")
check "store dashboard page opens ($code)" '[ "$code" = 200 ] && clean /tmp/body'
# 3.14: product with options, brand, new category, date-range report (real WooCommerce)
wpc eval 'if ( ! taxonomy_exists( "pa_size" ) ) { wc_create_attribute( array( "name" => "Size", "slug" => "size" ) ); }' >/dev/null 2>&1
curl -s -o /tmp/body -b "$JAR" -H "X-WP-Nonce: $RN" -H "Content-Type: application/json" -X POST -d '{"tax":"category","name":"Salwar Kameez"}' "$URL/?rest_route=/kenakata/v1/sd/terms"
CATID=$(grep -oP '"id":\K[0-9]+' /tmp/body | head -1)
check "store dashboard: new category made ($CATID)" '[ -n "$CATID" ] && grep -q "Salwar Kameez" /tmp/body'
curl -s -o /tmp/body -b "$JAR" -H "X-WP-Nonce: $RN" -H "Content-Type: application/json" -X POST -d '{"name":"Test Kameez","status":"publish","type":"variable","category_ids":['"${CATID:-0}"'],"image_ids":[],"attributes":[{"name":"Size","values":["S","M"]},{"name":"Colour","values":["Red","Blue"]}],"variations":[{"options":{"Size":"S","Colour":"Red"},"regular_price":"1500"},{"options":{"Size":"M","Colour":"Red"},"regular_price":"1500","manage_stock":true,"stock_quantity":4},{"options":{"Size":"S","Colour":"Blue"},"regular_price":"1600","sale_price":"1400"},{"options":{"Size":"M","Colour":"Blue"},"regular_price":"1600"}]}' "$URL/?rest_route=/kenakata/v1/sd/products"
VPID=$(grep -oP '^\{"id":\K[0-9]+' /tmp/body | head -1)
vinfo=$(wpc eval '$p = wc_get_product( '"${VPID:-0}"' ); if ( ! $p ) { echo "none"; return; } $a = $p->get_attributes(); echo $p->get_type(), "|", count( $p->get_children() ), "|", isset( $a["pa_size"] ) ? "global" : "own", "|", $p->get_variation_price( "min" ), "-", $p->get_variation_price( "max" ), "|", implode( ",", $p->get_category_ids() );')
check "product with options saved in WooCommerce (type|options|Size|price range|cat = $vinfo)" '[ "$vinfo" = "variable|4|global|1400-1600|$CATID" ] || [ "$vinfo" = "variable|4|global|1400.00-1600.00|$CATID" ]'
curl -s -o /tmp/body -b "$JAR" -H "X-WP-Nonce: $RN" "$URL/?rest_route=/kenakata/v1/sd/products/${VPID:-0}"
check "options come back with their names (Size / Colour)" 'grep -q "\"options\":{\"Size\":\"S\",\"Colour\":\"Red\"}" /tmp/body'
code=$(curl -sL -o /tmp/body -w "%{http_code}" "$URL/?p=${VPID:-0}")
check "the product page with options works ($code)" '[ "$code" = 200 ] && clean /tmp/body && grep -q "variations_form" /tmp/body'
SPID=$(wpc wc product create --user=1 --name="Plain Shirt" --regular_price=900 --porcelain 2>/dev/null)
wpc eval 'wp_update_post( array( "ID" => '"${SPID:-0}"' ) ); $p = wc_get_product( '"${SPID:-0}"' ); $a = new WC_Product_Attribute(); $a->set_name( "Fabric" ); $a->set_options( array( "Cotton" ) ); $a->set_visible( true ); $a->set_variation( false ); $p->set_attributes( array( $a ) ); $p->save();' >/dev/null 2>&1
curl -s -o /tmp/body -b "$JAR" -H "X-WP-Nonce: $RN" -H "Content-Type: application/json" -X POST -d '{"type":"variable","attributes":[{"name":"Size","values":["L","XL"]}],"variations":[{"options":{"Size":"L"},"regular_price":"950"},{"options":{"Size":"XL"},"regular_price":"990"}]}' "$URL/?rest_route=/kenakata/v1/sd/products/${SPID:-0}"
cinfo=$(wpc eval '$p = wc_get_product( '"${SPID:-0}"' ); $a = $p->get_attributes(); echo $p->get_type(), "|", count( $p->get_children() ), "|", isset( $a["fabric"] ) ? "kept" : "lost";')
check "simple product turned into one with options, its other details kept ($cinfo)" '[ "$cinfo" = "variable|2|kept" ]'
XID=$(wpc eval 'echo wc_get_product( '"${SPID:-0}"' )->get_children()[0];')
curl -s -o /tmp/body -b "$JAR" -H "X-WP-Nonce: $RN" -H "Content-Type: application/json" -X POST -d '{"variations":[{"id":'"${XID:-0}"',"remove":true}]}' "$URL/?rest_route=/kenakata/v1/sd/products/${SPID:-0}"
check "an option can be removed" '[ "$(wpc eval "echo count( wc_get_product( ${SPID:-0} )->get_children() );")" = 1 ]'
TODAY=$(date +%Y-%m-%d)
curl -s -o /tmp/body -b "$JAR" -H "X-WP-Nonce: $RN" "$URL/?rest_route=/kenakata/v1/sd/report/range&from=2026-01-01&to=$TODAY"
check "sales report for chosen dates" 'grep -q "\"orders\":" /tmp/body && grep -q "\"series\":" /tmp/body && ! grep -q "critical error" /tmp/body'

echo "== Order tracking with order number required"
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["tr_require_order"] = 1; kk_update_settings( $s );'
curl -sL -o /tmp/body "$URL/?pagename=track&kk_phone=01712345678"
check "phone alone shows no orders, asks for the order number" '! grep -q "kk-track-results" /tmp/body && grep -q "name=\"kk_order\"" /tmp/body'
curl -sL -o /tmp/body "$URL/?pagename=track&kk_phone=01712345678&kk_order=$OID"
check "phone + order number shows the order" 'grep -q "kk-track-results" /tmp/body && ! grep -q "No orders found" /tmp/body && clean /tmp/body'
curl -sL -o /tmp/body "$URL/?pagename=track&kk_phone=01799999999&kk_order=$OID"
check "a wrong phone with a real order number shows nothing" 'grep -q "No orders found" /tmp/body'

echo "== Speed switches and Turnstile on"
wpc eval '$s = (array) get_option( "kk_settings", array() ); foreach ( array( "speed_no_emoji", "speed_no_embeds", "speed_wc_assets", "speed_heartbeat", "turnstile_enable", "turnstile_login", "turnstile_checkout" ) as $k ) { $s[ $k ] = 1; } $s["turnstile_site"] = "1x00000000000000000000AA"; kk_update_settings( $s ); kk_save_secret( "turnstile_secret", "1x0000000000000000000000000000000AA" );'
for path in "/" "/?p=$PID" "/?page_id=$(wpc option get woocommerce_checkout_page_id)" "/?p=1"; do
	code=$(curl -sL -o /tmp/body -w "%{http_code}" "$URL$path")
	check "GET $path with speed switches → $code, no PHP errors" '[ "$code" = 200 ] && clean /tmp/body'
done
check "emoji script removed" '! curl -s "$URL/" | grep -q "wp-emoji"'
check "login popup has the Turnstile box (script loads only when opened)" 'curl -s "$URL/" | grep -q "data-kk-ts" && ! curl -s "$URL/" | grep -q "challenges.cloudflare.com/turnstile/v0/api.js"'
rm -f /tmp/c3; curl -s -o /dev/null -c /tmp/c3 -X POST -d "product_id=$PID&quantity=1" "$URL/?wc-ajax=kk_add"
check "checkout shows Turnstile (outside the part WooCommerce redraws)" 'curl -sL -b /tmp/c3 "$URL/?page_id=$(wpc option get woocommerce_checkout_page_id)" | grep -q "cf-turnstile"'
check "wp-login.php shows Turnstile" 'curl -s "$URL/wp-login.php" | grep -q "cf-turnstile"'
code=$(curl -s -o /tmp/body -w "%{http_code}" -d "log=admin&pwd=admin-pass-123&wp-submit=Log+In" "$URL/wp-login.php")
check "login without the Turnstile answer is refused" 'grep -q "security check" /tmp/body'
get "$URL/wp-admin/admin.php?page=kenakata-kit&tab=speed" >/dev/null
check "Speed & health tab shows the checkups" 'grep -q "kk-health" /tmp/body && clean /tmp/body'
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["turnstile_enable"] = 0; kk_update_settings( $s );'

echo "== 3.13: page-only styles, tracking not cached, live courier status"
check "home page: core styles only (no account/checkout/order/product styles)" 'curl -s "$URL/" | grep -q "kenakata-kit-css" && ! curl -s "$URL/" | grep -qE "kenakata-kit-(account|checkout|order|product)-css"'
check "product page loads the product styles" 'curl -sL "$URL/?p=$PID" | grep -q "kenakata-kit-product-css"'
check "cart page loads the checkout styles" 'curl -sL "$URL/?page_id=$(wpc option get woocommerce_cart_page_id)" | grep -q "kenakata-kit-checkout-css"'
check "account page loads the account styles" 'curl -sL "$URL/?page_id=$(wpc option get woocommerce_myaccount_page_id)" | grep -q "kenakata-kit-account-css"'
check "tracking page loads the order styles" 'curl -sL "$URL/?pagename=track" | grep -q "kenakata-kit-order-css"'
check "WooCommerce form fields keep their style everywhere (core)" 'grep -q "\.woocommerce form \.form-row label" "$WP/wp-content/plugins/kenakata-kit/assets/kenakata-kit.min.css"'
echo "== 3.29: feature styles only when switched on, speed budget"
kkset() { printf '%s' "$1" > /tmp/kkset.json; wpc eval '$s = (array) get_option( "kk_settings", array() ); foreach ( json_decode( file_get_contents( "/tmp/kkset.json" ), true ) ?: array() as $k => $v ) { $s[ $k ] = $v; } kk_update_settings( $s );' >/dev/null; }
wpc eval '$s = (array) get_option( "kk_settings", array() ); echo wp_json_encode( array_intersect_key( $s, array_flip( array( "wl_enable", "search_enable", "popup_enable", "mnav_enable", "sticky_enable", "rm_enable" ) ) ) );' > /tmp/kkfeat
kkset '{"wl_enable":0,"search_enable":0,"popup_enable":0,"mnav_enable":0,"sticky_enable":0,"rm_enable":0}'
curl -s "$URL/" > /tmp/home_off
check "features off: none of their styles load" '! grep -qE "kenakata-kit-(wishlist|search|popup|bbar|sticky|readmore)-css" /tmp/home_off && grep -q "kenakata-kit-css" /tmp/home_off'
kkset '{"wl_enable":1,"search_enable":1,"popup_enable":1,"mnav_enable":1,"sticky_enable":1,"rm_enable":1}'
curl -s "$URL/" > /tmp/home_on
check "features on: their styles load on the home page" 'for p in wishlist search popup bbar readmore; do grep -q "kenakata-kit-$p-css" /tmp/home_on || exit 1; done; ! grep -q "kenakata-kit-sticky-css" /tmp/home_on'
check "bottom bar: its fixed position is in the inline CSS (no layout shift when its stylesheet loads late)" 'grep -q "\.kk-bbar{position:fixed" /tmp/home_on'
check "sticky bar styles only on product pages" 'curl -sL "$URL/?p=$PID" | grep -q "kenakata-kit-sticky-css"'
check "settings screen loads every feature style for its previews" 'curl -s -b "$JAR" "$URL/wp-admin/admin.php?page=kenakata-kit" | grep -q "kenakata-kit-wishlist-css"'
# Speed budget: total size of the plugin's CSS + JS files a page loads (minified files on disk).
kkbytes() { grep -oE "plugins/kenakata-kit/assets/[a-z0-9.-]+\.(css|js)" "$1" | sort -u | while read -r f; do wc -c < "$WP/wp-content/$f"; done | awk '{s+=$1} END {print s+0}'; }
B_OFF=$(kkbytes /tmp/home_off); B_ON=$(kkbytes /tmp/home_on)
echo "    home page plugin CSS+JS: $B_OFF bytes (features off), $B_ON bytes (all on)"
check "speed budget: home page with default features <= 70 KB of plugin CSS+JS" '[ "$B_OFF" -gt 0 ] && [ "$B_OFF" -le 71680 ]'
check "speed budget: home page with every feature on <= 110 KB of plugin CSS+JS" '[ "$B_ON" -le 112640 ]'
check "speed budget: core stylesheet <= 33 KB minified" '[ "$(wc -c < "$WP/wp-content/plugins/kenakata-kit/assets/kenakata-kit.min.css")" -le 33792 ]'
CARP=$(wpc post create --post_type=page --post_status=publish --post_title="Carousel test" --post_content='[kk_products source="latest" limit="6" layout="carousel"]' --porcelain)
BRP=$(wpc post create --post_type=page --post_status=publish --post_title="Categories test" --post_content='[kk_categories hide_empty="no"]' --porcelain)
check "3.30: slider styles only where a carousel is shown" '! grep -q "kenakata-kit-carousel-css" /tmp/home_off && curl -sL "$URL/?page_id=$CARP" | grep -q "kenakata-kit-carousel-css"'
check "3.30: brand/category card styles only where cards are shown" '! grep -q "kenakata-kit-terms-css" /tmp/home_off && curl -sL "$URL/?page_id=$BRP" | grep -q "kenakata-kit-terms-css"'
check "3.30: carousel page draws the slider" 'curl -sL "$URL/?page_id=$CARP" | grep -q "kk-slider__track"'
PGP=$(wpc post create --post_type=page --post_status=publish --post_title="Paged list" --post_content='[kk_products source="latest" limit="1" pagination="numbers"]' --porcelain)
check "3.31: page-number styles only where a product list has page numbers" '! grep -q "kenakata-kit-lists-css" /tmp/home_off && curl -sL "$URL/?page_id=$PGP" | grep -q "kenakata-kit-lists-css" && curl -sL "$URL/?page_id=$PGP" | grep -q "kk-pagination"'
LMS=$(for i in 1 2 3; do curl -s -o /dev/null -w "%{time_total}\n" "$URL/"; done | sort -n | head -1)
echo "    home page time (fastest of 3): ${LMS}s"
wpc eval '$s = (array) get_option( "kk_settings", array() ); foreach ( json_decode( file_get_contents( "/tmp/kkfeat" ), true ) ?: array() as $k => $v ) { $s[ $k ] = $v; } kk_update_settings( $s );' >/dev/null
check "tracking results are never cached" 'curl -s -D - -o /dev/null "$URL/?pagename=track&kk_phone=01712345678" | grep -qi "cache-control: no-cache"'
mkdir -p "$WP/wp-content/mu-plugins"
cat > "$WP/wp-content/mu-plugins/kk-fake-courier.php" <<'PHP'
<?php
add_filter( 'pre_http_request', function ( $pre, $args, $url ) {
	if ( false === strpos( $url, 'status_by_cid' ) ) { return $pre; }
	update_option( 'kk_fake_calls', (int) get_option( 'kk_fake_calls' ) + 1 );
	return array( 'headers' => array(), 'body' => '{"status":200,"delivery_status":"delivered"}', 'response' => array( 'code' => 200, 'message' => 'OK' ), 'cookies' => array() );
}, 10, 3 );
PHP
LID=$(wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["tr_require_order"] = 0; $s["tr_live_courier"] = 1; $s["tr_auto_complete"] = 1; kk_update_settings( $s ); $o = wc_create_order(); $o->set_billing_phone( "01712345678" ); $o->update_meta_data( "_kk_courier_booking", array( "provider" => "steadfast", "consignment_id" => "999", "tracking_code" => "ABC", "status" => "pending", "booked_at" => time() - 86400, "checked_at" => time() - 7200 ) ); $o->update_meta_data( "_kk_courier", "steadfast" ); $o->update_meta_data( "_kk_tracking_url", "https://steadfast.com.bd/t/ABC" ); $o->set_status( "processing" ); $o->save(); update_option( "kk_fake_calls", 0 ); echo $o->get_id();' 2>/dev/null | tail -1)
curl -sL -o /tmp/body "$URL/?pagename=track&kk_phone=01712345678"
check "live courier status shown on the tracking page" 'grep -q "kk-order__live" /tmp/body && clean /tmp/body'
check "courier said Delivered → order Completed (setting on)" '[ "$(wpc eval "echo wc_get_order( $LID )->get_status();")" = completed ]'
curl -sL -o /dev/null "$URL/?pagename=track&kk_phone=01712345678"
check "the courier is asked only once (answer kept 30 minutes)" '[ "$(wpc option get kk_fake_calls)" = 1 ]'
rm -f "$WP/wp-content/mu-plugins/kk-fake-courier.php"
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["tr_live_courier"] = 0; $s["tr_auto_complete"] = 0; kk_update_settings( $s );'
KEYSAVE=$(wpc option get kk_license_key 2>/dev/null); wpc option delete kk_license_key >/dev/null 2>&1
get "$URL/wp-admin/admin.php?page=kenakata-kit&tab=license" >/dev/null
[ -n "$KEYSAVE" ] && wpc option update kk_license_key "$KEYSAVE" >/dev/null
check "License tab (no key): 'Order on WhatsApp' button with this site's address" 'grep -q "kk-buy-pro" /tmp/body && grep -q "wa.me/8801728366779" /tmp/body && grep -q "localhost" /tmp/body && clean /tmp/body'

echo "== 3.15: invoices, labels, courier sync only when pressed"
PO=$(wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["print_enable"] = 1; $s["print_shop_phone"] = "01700000000"; kk_update_settings( $s ); $p = new WC_Product_Simple(); $p->set_name( "Print Test Tee" ); $p->set_regular_price( 500 ); $p->set_sku( "PTT-1" ); $p->save(); $o = wc_create_order(); $o->add_product( $p, 2 ); $o->set_billing_first_name( "Rahim" ); $o->set_billing_last_name( "Uddin" ); $o->set_billing_phone( "01712345679" ); $o->set_billing_address_1( "House 5, Road 2, Mirpur" ); $o->set_billing_city( "Dhaka" ); $o->set_payment_method( "cod" ); $o->set_payment_method_title( "Cash on delivery" ); $sh = new WC_Order_Item_Shipping(); $sh->set_method_title( "Inside Dhaka" ); $sh->set_total( 60 ); $o->add_item( $sh ); $o->calculate_totals(); $o->set_status( "processing" ); $o->save(); echo $o->get_id();' 2>/dev/null | tail -1)
curl -sL -o /tmp/body -b "$JAR" "$(wpc eval "echo kk_sd_url();")"
PURL=$(grep -oP '"print":"\K[^"]+' /tmp/body | head -1 | sed 's#\\/#/#g; s#\\u0026#\&#g')
check "store dashboard gets a print link" '[ -n "$PURL" ] && echo "$PURL" | grep -q "action=kk_print"'
code=$(curl -s -o /tmp/body -w "%{http_code}" -b "$JAR" "$PURL&kind=invoice&ids=$PO")
check "invoice prints ($code): items, total, cash to collect, barcode" '[ "$code" = 200 ] && clean /tmp/body && grep -q "kkp-inv" /tmp/body && grep -q "Print Test Tee" /tmp/body && grep -q "Rahim Uddin" /tmp/body && grep -q "1,060\|1060" /tmp/body && grep -q "kkp-sum__cod" /tmp/body && grep -q "kkp-bc" /tmp/body && grep -q "window.print" /tmp/body'
code=$(curl -s -o /tmp/body -w "%{http_code}" -b "$JAR" "$PURL&kind=label&ids=$PO,$OID")
check "labels print ($code): two labels, phone, area, sender" '[ "$code" = 200 ] && clean /tmp/body && [ "$(grep -o "class=\"kkp-lab\"" /tmp/body | wc -l)" = 2 ] && grep -q "01712345679" /tmp/body && grep -q "Inside Dhaka" /tmp/body && grep -q "01700000000" /tmp/body'
code=$(curl -s -o /tmp/body -w "%{http_code}" -b "$JAR" "$URL/wp-admin/admin-post.php?action=kk_print&kind=invoice&ids=$PO&_wpnonce=bad")
check "print link with a wrong key is refused ($code)" '[ "$code" = 403 ] && ! grep -q "Print Test Tee" /tmp/body'
code=$(curl -s -o /tmp/body -w "%{http_code}" "$URL/wp-admin/admin-post.php?action=kk_print&kind=invoice&ids=$PO")
check "visitors cannot print orders ($code)" '! grep -q "Print Test Tee" /tmp/body'
get "$URL/wp-admin/admin.php?page=wc-orders" >/dev/null; [ -s /tmp/body ] && grep -q "kk_print_invoice" /tmp/body || get "$URL/wp-admin/edit.php?post_type=shop_order" >/dev/null
check "orders list has Print invoices / Print shipping labels" 'grep -q "kk_print_invoice" /tmp/body && grep -q "kk_print_label" /tmp/body'
red=$(wpc eval 'wp_set_current_user( 1 ); echo kk_bulk_handle( "x", "kk_print_label", array( '"$PO"' ) );' 2>/dev/null)
check "bulk Print shipping labels goes to the print page" 'echo "$red" | grep -q "kind=label" && echo "$red" | grep -q "ids='"$PO"'"'
cat > "$WP/wp-content/mu-plugins/kk-fake-courier.php" <<'PHP'
<?php
add_filter( 'pre_http_request', function ( $pre, $args, $url ) {
	if ( false === strpos( $url, 'status_by_cid' ) ) { return $pre; }
	update_option( 'kk_fake_calls', (int) get_option( 'kk_fake_calls' ) + 1 );
	return array( 'headers' => array(), 'body' => '{"status":200,"delivery_status":"in_review"}', 'response' => array( 'code' => 200, 'message' => 'OK' ), 'cookies' => array() );
}, 10, 3 );
PHP
SYN=$(wpc eval 'update_option( "kk_fake_calls", 0 ); $o = wc_create_order(); $o->update_meta_data( "_kk_courier_booking", array( "provider" => "steadfast", "consignment_id" => "777", "tracking_code" => "XYZ", "status" => "pending", "booked_at" => time() ) ); $o->set_status( "processing" ); $o->save(); wp_set_current_user( 1 ); $r = kk_bulk_courier_run( "kk_courier_sync", array( $o->get_id(), '"$PO"', '"$LID"' ) ); echo $r["done"], "|", $r["skipped"], "|", get_option( "kk_fake_calls" ), "|", wc_get_order( $o->get_id() )->get_meta( "_kk_courier_booking" )["status"];' 2>/dev/null | tail -1)
check "Sync: asks the courier only for parcels still on the way (done|skipped|calls|status = $SYN)" '[ "$SYN" = "1|2|1|in_review" ]'
rm -f "$WP/wp-content/mu-plugins/kk-fake-courier.php"
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["print_enable"] = 0; kk_update_settings( $s );'
code=$(curl -s -o /tmp/body -w "%{http_code}" -b "$JAR" "$PURL&kind=invoice&ids=$PO")
check "print switched off → no print page ($code)" '[ "$code" = 403 ] && ! grep -q "Print Test Tee" /tmp/body'

echo "== 3.15.1: side cart and a page builder's mini cart keep their own markup"
mkdir -p "$WP/wp-content/kk-fake"; echo '<div class="fake-builder-mc">BUILDER CART</div>' > "$WP/wp-content/kk-fake/mini-cart.php"
cat > "$WP/wp-content/mu-plugins/kk-fake-builder.php" <<'PHP'
<?php
add_filter( 'woocommerce_locate_template', function ( $t, $name ) { return 'cart/mini-cart.php' === $name ? WP_CONTENT_DIR . '/kk-fake/mini-cart.php' : $t; }, 10, 2 );
PHP
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["cart_drawer_enable"] = 1; kk_update_settings( $s );'
curl -s -o /tmp/body -X POST "$URL/?wc-ajax=get_refreshed_fragments"
check "builder mini cart keeps its template; side cart gets WooCommerce markup in its own fragment" 'php -r '"'"'$j = json_decode( file_get_contents( "/tmp/body" ), true ); $f = $j["fragments"]; exit( isset( $f["div.kk-drawer__content"] ) && false === strpos( $f["div.kk-drawer__content"], "BUILDER" ) && false !== strpos( $f["div.kk-drawer__content"], "woocommerce-mini-cart" ) && false !== strpos( $f["div.widget_shopping_cart_content"], "BUILDER CART" ) ? 0 : 1 );'"'"''
curl -sL -o /tmp/body "$URL/?post_type=product"
check "side cart in the page uses WooCommerce markup, not the builder's" 'grep -q "kk-drawer__content" /tmp/body && ! grep -q "kk-drawer__content\"><div class=\"fake-builder-mc" /tmp/body && clean /tmp/body'
rm -rf "$WP/wp-content/mu-plugins/kk-fake-builder.php" "$WP/wp-content/kk-fake"

echo "== 3.16: bKash / Nagad / Rocket by hand"
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["mp_enable"] = 1; $s["mp_bkash_number"] = "01728366779"; $s["mp_nagad_number"] = "01812345678"; $s["mp_nagad_type"] = "merchant"; $s["mp_amount"] = "delivery"; $s["mp_screenshot"] = "optional"; kk_update_settings( $s );'
rm -f /tmp/c3
curl -s -o /dev/null -b /tmp/c3 -c /tmp/c3 -X POST -d "product_id=$PID&quantity=1" "$URL/?wc-ajax=kk_add"
curl -sL -o /tmp/body -b /tmp/c3 -c /tmp/c3 "$URL/?page_id=$(wpc option get woocommerce_checkout_page_id)"
CN=$(grep -oP 'name="woocommerce-process-checkout-nonce" value="\K[^"]+' /tmp/body | head -1)
check "checkout shows bKash / Nagad with numbers, Send Money / Payment, advance amount" 'grep -q "payment_method_kk_mobile_pay" /tmp/body && grep -q "01728366779" /tmp/body && grep -q "Send Money" /tmp/body && grep -q "&quot;Payment&quot;\|\"Payment\"" /tmp/body && grep -q "kk-mp__amount" /tmp/body && grep -q "manual-pay" /tmp/body && clean /tmp/body'
# 3.38.1: an upper-case file name (as phones make them) must still end up on the order (checked below: "shot")
curl -s -o /tmp/body -b /tmp/c3 -F "shot=@$REPO/dev/ci/shot.png;type=image/png;filename=Payment.PNG" "$URL/?wc-ajax=kk_mp_upload"
TOK=$(grep -oP '"token":"\K[A-Za-z0-9]+' /tmp/body)
check "screenshot upload gives a token" '[ ${#TOK} = 32 ]'
printf '<?php echo 1;' > /tmp/evil.png
curl -s -o /tmp/body -b /tmp/c3 -F "shot=@/tmp/evil.png;type=image/png" "$URL/?wc-ajax=kk_mp_upload"
check "a file that is not a picture is refused" 'grep -q "error" /tmp/body && ! grep -q token /tmp/body'
check "uploaded pictures cannot be opened from the web" '[ "$(ls $WP/wp-content/uploads/kk-private/ | grep -c tmp-)" -ge 1 ] && [ -f $WP/wp-content/uploads/kk-private/.htaccess ]'
SM=$(wpc eval 'foreach ( WC_Shipping_Zones::get_zone( 0 )->get_shipping_methods( true ) as $m ) { echo $m->get_rate_id(); break; }')
CO="billing_first_name=Mim&billing_last_name=Akter&billing_phone=01712000111&billing_email=&billing_address_1=House+9+Road+3+Uttara&billing_city=Dhaka&billing_state=BD-13&billing_country=BD&shipping_method%5B0%5D=$SM&billing_delivery_area=$SM&payment_method=kk_mobile_pay&kk_mp_wallet=bkash&kk_mp_sender=01812000222&kk_mp_shot=$TOK&terms=1&woocommerce-process-checkout-nonce=$CN"
curl -s -o /tmp/body -b /tmp/c3 -c /tmp/c3 -X POST -d "$CO&kk_mp_trx=bad" "$URL/?wc-ajax=checkout"
check "wrong TrxID is refused at checkout" 'grep -q "\"result\":\"failure\"" /tmp/body && grep -q "Transaction ID" /tmp/body'
curl -s -o /tmp/body -b /tmp/c3 -c /tmp/c3 -X POST -d "$CO&kk_mp_trx=bk7x-9qw2lm" "$URL/?wc-ajax=checkout"
check "order placed with bKash TrxID" 'grep -q "\"result\":\"success\"" /tmp/body'
MPO=$(wpc eval '$o = wc_get_orders( array( "limit" => 1, "payment_method" => "kk_mobile_pay", "orderby" => "date", "order" => "DESC", "return" => "ids" ) ); echo $o ? $o[0] : 0;')
minfo=$(wpc eval '$o = wc_get_order( '"$MPO"' ); echo $o->get_status(), "|", $o->get_meta( "_kk_mp_trx" ), "|", $o->get_meta( "_kk_mp_sender" ), "|", (float) $o->get_meta( "_kk_mp_amount" ), "|", $o->get_meta( "_kk_mp_shot" ) ? "shot" : "noshot", "|", kk_mp_to_collect( $o ) == $o->get_total() ? "full" : "less", "|fee", kk_mp_order_fee( $o );')
check "order waits On hold with TrxID, sender, delivery charge + bKash 1.85% charge (60+2), screenshot; nothing deducted yet ($minfo)" '[ "$minfo" = "on-hold|BK7X9QW2LM|01812000222|62|shot|full|fee2" ]'
rm -f /tmp/c4; curl -s -o /dev/null -b /tmp/c4 -c /tmp/c4 -X POST -d "product_id=$PID&quantity=1" "$URL/?wc-ajax=kk_add"; curl -sL -o /tmp/body -b /tmp/c4 -c /tmp/c4 "$URL/?page_id=$(wpc option get woocommerce_checkout_page_id)"
CN2=$(grep -oP 'name="woocommerce-process-checkout-nonce" value="\K[^"]+' /tmp/body | head -1)
curl -s -o /tmp/body -b /tmp/c4 -c /tmp/c4 -X POST -d "${CO%%woocommerce-process*}woocommerce-process-checkout-nonce=$CN2&kk_mp_trx=BK7X9QW2LM" "$URL/?wc-ajax=checkout"
check "the same TrxID cannot be used for a second order" 'grep -q "\"result\":\"failure\"" /tmp/body && grep -q "already used" /tmp/body'
SHOT=$(wpc eval 'echo kk_mp_details( wc_get_order( '"$MPO"' ) )["shot"] ? "y" : "n";')
code=$(curl -s -o /tmp/body -w "%{http_code}" "$URL/wp-admin/admin-post.php?action=kk_mp_shot&order=$MPO")
check "visitors cannot see the screenshot ($code)" '! grep -q PNG /tmp/body'
curl -s -o /tmp/body -b "$JAR" -H "X-WP-Nonce: $RN" "$URL/?rest_route=/kenakata/v1/sd/orders/$MPO"
check "store dashboard shows the payment to check" 'grep -q "\"mpay\":{" /tmp/body && grep -q "BK7X9QW2LM" /tmp/body'
SURL=$(grep -oP '"shot":"\K[^"]+' /tmp/body | sed 's#\\/#/#g; s#\\u0026#\&#g; s#&amp;#\&#g')
code=$(curl -s -o /tmp/shot.out -w "%{http_code}" -b "$JAR" "$SURL")
check "staff can open the screenshot ($code)" '[ "$code" = 200 ] && file /tmp/shot.out | grep -q PNG'
curl -s -o /tmp/body -b "$JAR" -H "X-WP-Nonce: $RN" -H "Content-Type: application/json" -X POST -d '{"decision":"yes"}' "$URL/?rest_route=/kenakata/v1/sd/orders/$MPO/mpay"
dinfo=$(wpc eval '$o = wc_get_order( '"$MPO"' ); echo $o->get_status(), "|", (float) kk_mp_to_collect( $o ), "|", (float) $o->get_total(), "|", function_exists( "kk_courier_defaults" ) || ( function_exists( "kk_courier_load" ) && ( kk_courier_load() || true ) ) ? kk_courier_defaults( $o )["cod_amount"] : "x";')
check "Payment received → Processing, courier collects the rest ($dinfo)" 'IFS="|" read st col tot cod <<< "$dinfo"; [ "$st" = processing ] && [ "$(php -r "echo $tot - 62 == $col && $col == $cod ? 1 : 0;")" = 1 ]'
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["mp_enable"] = 0; kk_update_settings( $s );'
curl -s -o /dev/null -b /tmp/c4 -c /tmp/c4 -X POST -d "product_id=$PID&quantity=1" "$URL/?wc-ajax=kk_add"; curl -sL -o /tmp/body -b /tmp/c4 "$URL/?page_id=$(wpc option get woocommerce_checkout_page_id)"
check "switched off → not offered at checkout" '! grep -q "payment_method_kk_mobile_pay" /tmp/body && clean /tmp/body'

echo "== 3.16.1: block editor styles only where blocks are used"
# Not with WordPress 7.2's default theme (Ipsum): it uses block style variations, and WordPress's own
# "block-style-variation-styles" needs wp-block-library. The plugin dequeues it, WordPress prints it as that
# dependency, and the page needs it (traced 15 Dec 2026). Twenty Twenty-Five has no such dependency.
OLD_THEME=$(wpc option get stylesheet)
wpc theme activate twentytwentyfive >/dev/null 2>&1 || true
BP=$(wpc post create --post_type=post --post_status=publish --post_title="Block post" --post_content='<!-- wp:paragraph --><p>Hello blocks</p><!-- /wp:paragraph -->' --porcelain)
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["speed_block_css"] = 1; kk_update_settings( $s );'
curl -sL -o /tmp/body "$URL/?page_id=$CARDS"
check "page without blocks: no block-library CSS" '! grep -q "wp-block-library-css" /tmp/body && clean /tmp/body'
curl -sL -o /tmp/body "$URL/?p=$BP"
check "post written with blocks keeps its block styles" 'grep -Eq "wp-block-library|wp-block-paragraph" /tmp/body'
echo '<?php add_action( "wp_enqueue_scripts", function () { wp_enqueue_style( "wp-block-library" ); }, 500 );' > "$WP/wp-content/mu-plugins/kk-late-blocks.php"
curl -sL -o /tmp/body "$URL/?page_id=$CARDS"
check "also when another plugin adds it back late" '! grep -q "wp-block-library-css" /tmp/body && clean /tmp/body'
rm -f "$WP/wp-content/mu-plugins/kk-late-blocks.php"
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["speed_block_css"] = 0; kk_update_settings( $s );'
wpc theme activate "$OLD_THEME" >/dev/null 2>&1 || true

echo "== 3.16.2: header cart icon opens the side cart"
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["cart_drawer_enable"] = 1; $s["cart_drawer_takeover"] = 1; kk_update_settings( $s );'
curl -sL -o /tmp/body "$URL/?page_id=$CARDS"
check "takeover on: body class, script told, no PHP errors" 'grep -q "kk-drawer-take" /tmp/body && grep -q "\"drawerTake\":1\|drawerTake\":\"1\"" /tmp/body && clean /tmp/body'
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["cart_drawer_takeover"] = 0; kk_update_settings( $s );'
curl -sL -o /tmp/body "$URL/?page_id=$CARDS"
check "takeover off: header carts left alone" '! grep -q "kk-drawer-take" /tmp/body'

echo "== 3.17: fake-order shield (blocked numbers, pay first after many returns)"
wpc option update woocommerce_cod_settings '{"enabled":"yes","title":"Cash on delivery"}' --format=json >/dev/null
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["mp_enable"] = 1; $s["mp_bkash_number"] = "01728366779"; $s["mp_amount"] = "delivery"; $s["gd_risk_enable"] = 1; $s["gd_risk_min"] = 2; $s["gd_risk_rate"] = 50; $s["gd_blacklist_enable"] = 1; $s["gd_blacklist_action"] = "block"; $s["gd_skip_staff"] = 1; $s["co_throttle_enable"] = 0; kk_update_settings( $s ); foreach ( array( "cancelled", "failed", "completed" ) as $st ) { $o = wc_create_order(); $o->set_billing_phone( "01712000333" ); $o->set_status( $st ); $o->save(); }'
risk=$(wpc eval 'echo implode( "|", kk_shield_verdict( "01712000333" ) ) === "" ? "none" : kk_shield_verdict( "01712000333" )[0], "/", kk_shield_verdict( "01799000444" )[0] === "" ? "fine" : "x";')
check "2 of 3 orders not received → pay first; a new customer is fine ($risk)" '[ "$risk" = "advance/fine" ]'
rm -f /tmp/c5; curl -s -o /dev/null -b /tmp/c5 -c /tmp/c5 -X POST -d "product_id=$PID&quantity=1" "$URL/?wc-ajax=kk_add"
curl -sL -o /tmp/body -b /tmp/c5 -c /tmp/c5 "$URL/?page_id=$(wpc option get woocommerce_checkout_page_id)"
CN5=$(grep -oP 'name="woocommerce-process-checkout-nonce" value="\K[^"]+' /tmp/body | head -1)
UN=$(grep -oP '"update_order_review_nonce":"\K[^"]+' /tmp/body | head -1)
curl -s -o /tmp/body -b /tmp/c5 -c /tmp/c5 -X POST --data-urlencode "security=$UN" --data-urlencode "post_data=billing_phone=01712000333&billing_first_name=Risky" "$URL/?wc-ajax=update_order_review"
check "risky phone: cash on delivery hidden, bKash shown, note shown" '! grep -q "payment_method_cod" /tmp/body && grep -q "payment_method_kk_mobile_pay" /tmp/body && grep -q "kk-shield-note" /tmp/body'
curl -s -o /tmp/body -b /tmp/c5 -c /tmp/c5 -X POST --data-urlencode "security=$UN" --data-urlencode "post_data=billing_phone=01799000444&billing_first_name=Good" "$URL/?wc-ajax=update_order_review"
check "good phone: cash on delivery offered" 'grep -q "payment_method_cod" /tmp/body'
SM5=$(wpc eval 'foreach ( WC_Shipping_Zones::get_zone( 0 )->get_shipping_methods( true ) as $m ) { echo $m->get_rate_id(); break; }')
CO5="billing_first_name=Risky&billing_last_name=R&billing_address_1=Road+1&billing_city=Dhaka&billing_state=BD-13&billing_country=BD&shipping_method%5B0%5D=$SM5&billing_delivery_area=$SM5&terms=1&woocommerce-process-checkout-nonce=$CN5"
curl -s -o /tmp/body -b /tmp/c5 -c /tmp/c5 -X POST -d "$CO5&billing_phone=01712000333&payment_method=cod" "$URL/?wc-ajax=checkout"
check "risky phone cannot place a cash on delivery order (even sent by hand)" 'grep -q "\"result\":\"failure\"" /tmp/body && grep -q "earlier orders\|Invalid payment method" /tmp/body'
BLO=$(wpc eval '$o = wc_create_order(); $o->set_billing_phone( "01711000555" ); $o->set_status( "processing" ); $o->save(); echo $o->get_id();')
curl -s -o /tmp/body -b "$JAR" -H "X-WP-Nonce: $RN" -H "Content-Type: application/json" -X POST -d '{}' "$URL/?rest_route=/kenakata/v1/sd/orders/$BLO/block"
check "store dashboard: block this number" 'grep -q "\"blocked\":true" /tmp/body && [ "$(wpc eval "echo kk_is_blacklisted( \"+8801711000555\" ) ? 1 : 0;")" = 1 ]'
curl -s -o /tmp/body -b /tmp/c5 -c /tmp/c5 -X POST -d "$CO5&billing_phone=01711000555&payment_method=cod" "$URL/?wc-ajax=checkout"
check "blocked number is refused at checkout" 'grep -q "\"result\":\"failure\"" /tmp/body && grep -q "cannot take orders from this number" /tmp/body'
curl -s -o /tmp/body -b "$JAR" -H "X-WP-Nonce: $RN" -H "Content-Type: application/json" -X POST -d '{"remove":true}' "$URL/?rest_route=/kenakata/v1/sd/orders/$BLO/block"
check "unblock works" 'grep -q "\"blocked\":false" /tmp/body'
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["gd_blacklist_text"] = "01711000666 sent 3 fake orders"; kk_update_settings( $s );'
check "numbers typed in the settings are blocked too" '[ "$(wpc eval "echo kk_is_blacklisted( \"01711000666\" ) ? 1 : 0;")" = 1 ]'
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["gd_risk_enable"] = 0; $s["gd_blacklist_enable"] = 0; $s["mp_enable"] = 0; kk_update_settings( $s );'
curl -s -o /tmp/body -b /tmp/c5 -c /tmp/c5 -X POST --data-urlencode "security=$UN" --data-urlencode "post_data=billing_phone=01712000333" "$URL/?wc-ajax=update_order_review"
check "switched off → cash on delivery for everyone" 'grep -q "payment_method_cod" /tmp/body'

echo "== 3.18: guide and help links"
get "$URL/wp-admin/admin.php?page=kenakata-kit&tab=courier" >/dev/null
check "courier settings link to the courier panels" 'grep -q "kk-help-link" /tmp/body && grep -q "steadfast.com.bd/login" /tmp/body && grep -q "merchant.pathao.com" /tmp/body && clean /tmp/body'
check "guide has the roadmap with settings buttons" 'grep -q "id=\"roadmap\"" "$WP/wp-content/plugins/kenakata-kit/docs/index.html" && grep -q "data-tab=\"courier\"" "$WP/wp-content/plugins/kenakata-kit/docs/index.html"'

echo "== 3.19: district and thana at checkout"
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["co_district_enable"] = 1; $s["co_thana_mode"] = "required"; $s["co_throttle_enable"] = 0; kk_update_settings( $s );'
rm -f /tmp/c6; curl -s -o /dev/null -b /tmp/c6 -c /tmp/c6 -X POST -d "product_id=$PID&quantity=1" "$URL/?wc-ajax=kk_add"
curl -sL -o /tmp/body -b /tmp/c6 -c /tmp/c6 "$URL/?page_id=$(wpc option get woocommerce_checkout_page_id)"
CN6=$(grep -oP 'name="woocommerce-process-checkout-nonce" value="\K[^"]+' /tmp/body | head -1)
check "checkout asks for district (64) and thana; list for the script" 'grep -q "id=\"billing_state\"" /tmp/body && [ "$(grep -o "value=\"BD-[0-9]*\"" /tmp/body | sort -u | wc -l)" = 64 ] && grep -q "id=\"billing_city\"" /tmp/body && grep -q "kkThanas" /tmp/body && grep -q "Mirpur" /tmp/body && clean /tmp/body'
SM6=$(wpc eval 'foreach ( WC_Shipping_Zones::get_zone( 0 )->get_shipping_methods( true ) as $m ) { echo $m->get_rate_id(); break; }')
CO6="billing_first_name=Thana&billing_phone=01713000777&billing_address_1=House+3&billing_country=BD&shipping_method%5B0%5D=$SM6&billing_delivery_area=$SM6&payment_method=cod&terms=1&woocommerce-process-checkout-nonce=$CN6"
curl -s -o /tmp/body -b /tmp/c6 -c /tmp/c6 -X POST -d "$CO6&billing_state=BD-13" "$URL/?wc-ajax=checkout"
check "thana required → order refused without it" 'grep -q "\"result\":\"failure\"" /tmp/body'
curl -s -o /tmp/body -b /tmp/c6 -c /tmp/c6 -X POST -d "$CO6&billing_state=BD-60&billing_city=Mirpur" "$URL/?wc-ajax=checkout"
check "thana from another district is refused" 'grep -q "\"result\":\"failure\"" /tmp/body && grep -q "does not match the district" /tmp/body'
curl -s -o /tmp/body -b /tmp/c6 -c /tmp/c6 -X POST -d "$CO6&billing_state=BD-13&billing_city=Mirpur" "$URL/?wc-ajax=checkout"
TID=$(grep -oP '"order_id":\K[0-9]+' /tmp/body | head -1)
tinfo=$(wpc eval '$o = wc_get_order( '"${TID:-0}"' ); echo $o ? $o->get_billing_state() . "|" . $o->get_billing_city() : "none";')
check "order saved with district and thana ($tinfo)" '[ "$tinfo" = "BD-13|Mirpur" ]'
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["co_district_enable"] = 0; $s["co_throttle_enable"] = 1; kk_update_settings( $s );'
curl -sL -o /tmp/body -b /tmp/c6 -c /tmp/c6 "$URL/?page_id=$(wpc option get woocommerce_checkout_page_id)"
check "switched off → no district / thana fields" '! grep -q "id=\"billing_state\"" /tmp/body && ! grep -q "kkThanas" /tmp/body'

echo "== 3.21.1: updater picks the highest release, not GitHub's latest mark"
UV=$(wpc eval 'add_filter( "pre_http_request", function ( $p, $a, $u ) { if ( false === strpos( $u, "api.github.com" ) ) { return $p; } $rel = function ( $v, $pre = false ) { return array( "tag_name" => "v$v", "prerelease" => $pre, "html_url" => "https://github.com/x/y/releases/tag/v$v", "body" => "", "published_at" => "", "assets" => array( array( "name" => "kenakata-kit-$v.zip", "browser_download_url" => "https://github.com/x/y/releases/download/v$v/kenakata-kit-$v.zip" ) ) ); }; return array( "headers" => array(), "body" => wp_json_encode( array( $rel( "3.20.0" ), $rel( "3.21.0" ), $rel( "9.0.0", true ) ) ), "response" => array( "code" => 200, "message" => "OK" ), "cookies" => array(), "filename" => null ); }, 10, 3 ); $l = kk_update_latest( true ); echo $l ? $l["v"] : "none"; delete_site_transient( "kk_update_latest" );')
check "newest version found even when an older one is marked latest ($UV)" '[ "$UV" = "3.21.0" ]'

echo "== 3.22: \"View all\" under a limited brand / category list"
VA=$(wpc eval 'foreach ( array( "Cat A", "Cat B", "Cat C" ) as $n ) { wp_insert_term( $n, "product_cat" ); } foreach ( get_terms( array( "taxonomy" => "product_cat", "hide_empty" => false ) ) as $t ) { wp_update_term( $t->term_id, "product_cat", array( "description" => "x" ) ); } echo do_shortcode( "[kk_categories limit=\"1\" hide_empty=\"no\" layout=\"grid\"]" ) . "|||" . do_shortcode( "[kk_categories limit=\"1\" hide_empty=\"no\" layout=\"grid\" all_url=\"https://example.com/all\" all_text=\"Everything\"]" ) . "|||" . do_shortcode( "[kk_categories limit=\"50\" hide_empty=\"no\" layout=\"grid\"]" );')
check "limited list: View all link (shop page by default)" 'echo "$VA" | cut -d"|" -f1 | grep -q "kk-terms-all"'
check "own link and text are used" 'echo "$VA" | grep -q "example.com/all" && echo "$VA" | grep -q "Everything"'
check "nothing left over: no View all link" '! echo "$VA" | awk -F"[|][|][|]" "{print \$3}" | grep -q "kk-terms-all"'

echo "== 3.23: name as a logo for cards without a picture"
NW=$(wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["cards_noimg"] = "name"; kk_update_settings( $s ); echo do_shortcode( "[kk_categories limit=\"3\" hide_empty=\"no\" layout=\"grid\"]" ); $s["cards_noimg"] = "letter"; kk_update_settings( $s );')
check "card without a picture shows the name as a logo" 'echo "$NW" | grep -q "kk-term-card__word" && echo "$NW" | grep -q "has-word"'
IM=$(wpc eval '$up = wp_upload_dir(); $f = $up["path"] . "/kk-term-test.png"; $im = imagecreatetruecolor( 40, 40 ); imagepng( $im, $f ); $id = wp_insert_attachment( array( "post_mime_type" => "image/png", "post_title" => "t", "post_status" => "inherit" ), $f ); require_once ABSPATH . "wp-admin/includes/image.php"; wp_update_attachment_metadata( $id, wp_generate_attachment_metadata( $id, $f ) ); $t = wp_insert_term( "Pic Cat", "product_cat" ); update_term_meta( $t["term_id"], "thumbnail_id", $id ); echo do_shortcode( "[kk_categories limit=\"50\" hide_empty=\"no\" layout=\"grid\"]" );')
check "card picture carries the name as alt text, hidden from screen readers" 'echo "$IM" | grep -q "<span class=\"kk-term-card__media\" aria-hidden=\"true\"><img[^>]*alt=\"Pic Cat\""'
TI=$(wpc eval '$t = get_term_by( "name", "Pic Cat", "product_cat" ); $e = do_shortcode( "[kk_term_intro term=\"" . $t->slug . "\"]" ); update_term_meta( $t->term_id, "_kk_intro", "Short <b>intro</b> here." ); echo "[" . $e . "]" . do_shortcode( "[kk_term_intro term=\"" . $t->term_id . "\"]" ) . do_shortcode( "[kk_term_intro]" );')
check "[kk_term_intro] shows nothing while empty, the intro when written" 'echo "$TI" | grep -q "^\[\]<div class=\"kk-term-intro\"><p>Short <b>intro</b> here.</p>" && [ "$(echo "$TI" | grep -o "kk-term-intro" | wc -l)" = 1 ]'

echo "== 3.24: product card pictures carry the product name as alt"
CA=$(wpc eval '$p = wc_get_products( array( "limit" => 1 ) )[0]; set_post_thumbnail( $p->get_id(), (int) get_option( "woocommerce_placeholder_image" ) ); $p = wc_get_product( $p->get_id() ); echo ( false !== strpos( kk_render_product_card( $p ), "alt=\"" . esc_attr( $p->get_name() ) . "\"" ) ) ? "yes" : "no";')
check "card picture alt = product name ($CA)" '[ "$CA" = yes ]'

echo "== 3.21: order messages"
MSO=$(wpc eval '$o = wc_create_order(); $o->set_billing_first_name( "Rahim" ); $o->set_billing_phone( "01711000777" ); $o->set_billing_email( "rahim@example.com" ); $o->set_total( 1250 ); $o->set_status( "processing" ); $o->save(); echo $o->get_id();')
curl -s -o /tmp/body -b "$JAR" -H "X-WP-Nonce: $RN" "$URL/?rest_route=/kenakata/v1/sd/orders/$MSO"
check "messages off: nothing in the order" 'grep -q "\"messages\":null" /tmp/body'
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["msg_enable"] = 1; $s["msg_sms_enable"] = 1; $s["msg_sms_url"] = "https://sms.invalid/api?to={phone88}&m={message}"; kk_update_settings( $s );'
curl -s -o /tmp/body -b "$JAR" -H "X-WP-Nonce: $RN" "$URL/?rest_route=/kenakata/v1/sd/orders/$MSO"
check "messages on: templates filled with name and order number, WhatsApp link" 'grep -q "Hello Rahim, thank you for your order #$MSO" /tmp/body && grep -q "wa.me\\\\/8801711000777" /tmp/body && grep -q "\"sms\":true" /tmp/body'
curl -s -o /tmp/body -b "$JAR" -H "X-WP-Nonce: $RN" -H "Content-Type: application/json" -X POST -d '{"channel":"email","text":"Your parcel leaves today"}' "$URL/?rest_route=/kenakata/v1/sd/orders/$MSO/message"
check "email message becomes a customer note" '[ "$(wpc eval "foreach ( wc_get_order_notes( array( \"order_id\" => $MSO ) ) as \$n ) { if ( \$n->customer_note && false !== strpos( \$n->content, \"parcel leaves today\" ) ) { echo 1; break; } }")" = 1 ]'
code=$(curl -s -o /tmp/body -w "%{http_code}" -b "$JAR" -H "X-WP-Nonce: $RN" -H "Content-Type: application/json" -X POST -d '{"channel":"sms","text":"Hi"}' "$URL/?rest_route=/kenakata/v1/sd/orders/$MSO/message")
check "SMS gateway failure is reported, not hidden ($code)" '{ [ "$code" = 502 ] || [ "$code" = 400 ]; } && grep -q "SMS gateway" /tmp/body'
code=$(curl -s -o /tmp/body -w "%{http_code}" -b "$JAR" -H "X-WP-Nonce: $RN" -H "Content-Type: application/json" -X POST -d '{"channel":"email","text":"  "}' "$URL/?rest_route=/kenakata/v1/sd/orders/$MSO/message")
check "empty message refused ($code)" '[ "$code" = 400 ]'
code=$(curl -s -o /dev/null -w "%{http_code}" -H "Content-Type: application/json" -X POST -d '{"channel":"email","text":"x"}' "$URL/?rest_route=/kenakata/v1/sd/orders/$MSO/message")
check "guests cannot send messages ($code)" '[ "$code" = 401 ] || [ "$code" = 403 ]'
get "$URL/wp-admin/post.php?post=$MSO&action=edit" >/dev/null; [ -s /tmp/body ] && grep -q "kk-messages" /tmp/body || get "$URL/wp-admin/admin.php?page=wc-orders&action=edit&id=$MSO" >/dev/null
check "order screen: WhatsApp message box" 'grep -q "kk-messages" /tmp/body && grep -q "wa.me/8801711000777?text=" /tmp/body && clean /tmp/body'
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["msg_enable"] = 0; $s["msg_sms_enable"] = 0; kk_update_settings( $s );'

echo "== 3.20: login pause, trusted browser, lift the pause"
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["sec_limit_login"] = 1; $s["sec_login_attempts"] = 3; kk_update_settings( $s );'
login() { curl -s -o /tmp/lbody -w "%{http_code}" -b "$1" -c "$1" -d "log=admin&pwd=$2&wp-submit=Log+In&testcookie=1&redirect_to=$URL/wp-admin/profile.php" "$URL/wp-login.php"; }
rm -f /tmp/jt /tmp/jw; curl -s -o /dev/null -c /tmp/jt "$URL/wp-login.php"; curl -s -o /dev/null -c /tmp/jw "$URL/wp-login.php"
code=$(login /tmp/jt admin-pass-123)
check "a good login marks the browser as trusted" '[ "$code" = 302 ] && grep -q "kk_td_" /tmp/jt'
for i in 1 2 3; do login /tmp/jw wrong-pass >/dev/null; done
code=$(login /tmp/jw admin-pass-123)
# The reset link is wp_lostpassword_url(): WordPress' own page, or the My Account "lost-password" page when WooCommerce filters it (WC 8.x).
check "after 3 wrong passwords the right password is refused, with an error and a reset-password link ($code)" '[ "$code" = 200 ] && grep -q "login_error" /tmp/lbody && grep -Eq "action=lostpassword|lost-password" /tmp/lbody'
get "$URL/wp-admin/admin.php?page=kenakata-kit&tab=security" >/dev/null
check "Security tab lists the pause with a button to lift it" 'grep -q "Lift all pauses now" /tmp/body && clean /tmp/body'
UL=$(grep -oP 'href="\K[^"]*kk_login_unlock[^"]*' /tmp/body | head -1 | sed 's/&amp;/\&/g; s/&#038;/\&/g')
code=$(login /tmp/jt admin-pass-123)
check "the owner's trusted browser still logs in ($code)" '[ "$code" = 302 ]'
for i in 1 2 3; do login /tmp/jw wrong-pass >/dev/null; done
curl -s -o /dev/null -b "$JAR" "$UL"
code=$(login /tmp/jw admin-pass-123)
check "after lifting the pause, login works again ($code)" '[ "$code" = 302 ]'
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["sec_limit_login"] = 0; kk_update_settings( $s );'

echo "== Bots"
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["speed_robots_shop"] = 1; $s["speed_bot_block"] = 1; $s["speed_ai_block"] = 1; kk_update_settings( $s );'
check "robots.txt keeps crawlers off search/sort/filter pages and names the blocked bots" 'curl -s "$URL/?robots=1" | grep -q "orderby" && curl -s "$URL/?robots=1" | grep -q "User-agent: AhrefsBot"'
check "robots.txt has one User-agent: * group" '[ "$(curl -s "$URL/?robots=1" | grep -c "^User-agent: \*")" = 1 ]'
code=$(curl -s -o /dev/null -w "%{http_code}" -A "Mozilla/5.0 (compatible; AhrefsBot/7.0; +http://ahrefs.com/robot/)" "$URL/?p=$PID")
check "SEO-tool bot gets 403 ($code)" '[ "$code" = 403 ]'
code=$(curl -s -o /dev/null -w "%{http_code}" -A "Mozilla/5.0 AppleWebKit/537.36 (KHTML, like Gecko; compatible; GPTBot/1.2; +https://openai.com/gptbot)" "$URL/")
check "AI crawler gets 403 ($code)" '[ "$code" = 403 ]'
code=$(curl -sL -o /dev/null -w "%{http_code}" -A "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)" "$URL/?p=$PID")
check "Googlebot still gets the page ($code)" '[ "$code" = 200 ]'
code=$(curl -s -o /dev/null -w "%{http_code}" -A "Mozilla/5.0 (compatible; AhrefsBot/7.0)" "$URL/?robots=1")
check "blocked bots can still read robots.txt ($code)" '[ "$code" = 200 ]'
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["speed_bot_block"] = 0; $s["speed_ai_block"] = 0; kk_update_settings( $s );'

echo "== SEO & Google (product schema delivery/returns, price answer)"
curl -sL -o /tmp/body "$URL/?p=$PID"
# WooCommerce 11.4+ puts its own shippingDetails in the Offer; count it so the checks below know (CI 3.38.3).
WCSHIP=$(grep -o '"shippingDetails"' /tmp/body | wc -l | tr -d ' ')
echo "  (WooCommerce's own shippingDetails in the page: $WCSHIP)"
check "SEO extras off by default: no price block, no Kenakata return policy" '! grep -q "kk-price-faq" /tmp/body && ! grep -q "MerchantReturnFiniteReturnWindow" /tmp/body'
wpc eval '$z = new WC_Shipping_Zone(); $z->set_zone_name( "CI Bangladesh" ); $z->add_location( "BD", "country" ); $z->save(); foreach ( array( array( "Inside Dhaka", 80 ), array( "Outside Dhaka", 150 ) ) as $r ) { $i = $z->add_shipping_method( "flat_rate" ); update_option( "woocommerce_flat_rate_" . $i . "_settings", array( "title" => $r[0], "cost" => $r[1], "tax_status" => "none", "enabled" => "yes" ) ); } $s = (array) get_option( "kk_settings", array() ); $s["seo_schema_enable"] = 1; $s["seo_return_mode"] = "days"; $s["seo_pricefaq_enable"] = 1; kk_update_settings( $s );'
wpc post update "$PID" --post_content='<p>A cotton saree for daily wear.</p>' >/dev/null
curl -sL -o /tmp/body "$URL/?p=$PID"
check "product page: price block shown exactly once, no PHP errors" '[ "$(grep -o "class=\"kk-price-faq\"" /tmp/body | wc -l)" = 1 ] && clean /tmp/body'
check "product schema has shipping details (80 + 150, or WooCommerce's own) and the return policy" 'grep -q "\"shippingDetails\"" /tmp/body && grep -q "MerchantReturnFiniteReturnWindow" /tmp/body && { [ "$WCSHIP" != 0 ] || { grep -q "\"value\":80" /tmp/body && grep -q "\"value\":150" /tmp/body; }; }'
check "shippingDetails not added twice when WooCommerce has its own" '[ "$WCSHIP" = 0 ] || [ "$(grep -o "\"shippingDetails\"" /tmp/body | wc -l | tr -d " ")" = "$WCSHIP" ]'
grep -o '"shippingDetails".\{0,400\}' /tmp/body | head -c 900; echo
check "price block shows the live price and the delivery charges" 'grep -o "<div class=\"kk-price-faq\">.*" /tmp/body | grep -q "1,500" && grep -o "<div class=\"kk-price-faq\">.*" /tmp/body | grep -q "Inside Dhaka"'
code=$(get "$URL/wp-admin/admin.php?page=kenakata-kit&tab=seo")
check "SEO & Google tab opens, no PHP errors" '[ "$code" = 200 ] && grep -q "seo_schema_enable" /tmp/body && clean /tmp/body'
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["seo_schema_enable"] = 0; $s["seo_pricefaq_enable"] = 0; kk_update_settings( $s );'
wpc post update "$PID" --post_content='<h2>Test Saree</h2><p>A cotton saree for daily wear.</p><h2>Fabric</h2><p>Cotton.</p><h3>Care</h3><p>Hand wash.</p><h2>How to wear</h2><p>Drape.</p><h2>Delivery</h2><p>All over Bangladesh.</p>' >/dev/null
curl -sL -o /tmp/body "$URL/?p=$PID"
check "table of contents off by default" '! grep -q "kk-toc" /tmp/body'
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["seo_toc_enable"] = 1; kk_update_settings( $s );'
curl -sL -o /tmp/body "$URL/?p=$PID"
check "table of contents: shown once with links to the headings, no PHP errors" '[ "$(grep -o "class=\"kk-toc\"" /tmp/body | wc -l)" = 1 ] && grep -q "href=\"#fabric\"" /tmp/body && grep -q "<h2 id=\"fabric\"" /tmp/body && clean /tmp/body'
check "table of contents: starts after the name heading, H3 left out by default" '! grep -q "href=\"#test-saree\"" /tmp/body && ! grep -q "href=\"#care\"" /tmp/body'
check "table of contents: Rank Math sees Kenakata Kit as a TOC plugin" '[ "$(wpc eval "echo implode(\",\", array_keys( apply_filters( \"rank_math/researches/toc_plugins\", array() ) ) );")" = "kenakata-kit/kenakata-kit.php" ]'
wpc eval '$s = (array) get_option( "kk_settings", array() ); $s["seo_toc_enable"] = 0; kk_update_settings( $s );'

echo "== Shop features in a real browser (dev/e2e-shop.js)"
kkset '{"card_enable":1,"cart_drawer_enable":1,"cart_drawer_auto_open":1,"wl_enable":1,"search_enable":1,"popup_enable":1,"qa_enable":1,"rv_enable":1,"mnav_enable":1,"turnstile_enable":0}'
UIP=$(wpc post create --post_type=page --post_status=publish --post_title="Shop UI" --post_content='[kk_live_search mode="bar"] [kk_account_link] [kk_wishlist_link] [kk_cart_icon] [kk_products source="latest" limit="4" columns="4"]' --porcelain)
WLP=$(wpc post create --post_type=page --post_status=publish --post_title="Saved" --post_content='[kk_wishlist]' --porcelain)
if command -v node >/dev/null 2>&1; then
	KK_CAROUSEL_PAGE="$CARP" KK_TERMS_PAGE="$BRP" node "$(dirname "$0")/../e2e-shop.js" "$URL" "$UIP" "$WLP" "$PID" /tmp/kk-shop-e2e > /tmp/e2e-shop.log 2>&1
	sed 's/^/  /' /tmp/e2e-shop.log | grep -v "passed, " 
	EP=$(grep -c "✓" /tmp/e2e-shop.log); EF=$(grep -c "✗" /tmp/e2e-shop.log)
	PASSES=$((PASSES+EP)); FAILS=$((FAILS+EF))
	echo "== Faster Buy Now in a real browser"
	kkset '{"buynow_fast":1}'
	KK_FAST_BUY=1 node "$(dirname "$0")/../e2e-shop.js" "$URL" "$UIP" "$WLP" "$PID" /tmp/kk-shop-e2e > /tmp/e2e-fast.log 2>&1
	sed 's/^/  /' /tmp/e2e-fast.log | grep -v "passed, "
	EP=$(grep -c "✓" /tmp/e2e-fast.log); EF=$(grep -c "✗" /tmp/e2e-fast.log)
	PASSES=$((PASSES+EP)); FAILS=$((FAILS+EF))
	kkset '{"buynow_fast":0}'
else
	echo "  (node not found: browser test skipped)"
fi
echo "== Elementor widgets without Elementor (dev/elementor-test)"
if command -v node >/dev/null 2>&1 && [ -x /usr/bin/google-chrome ] && node -e 'process.exit(typeof WebSocket==="function"?0:1)'; then
	ET="$(dirname "$0")/../elementor-test"
	mkdir -p "$WP/wp-content/mu-plugins/kkew"
	cp "$ET/kk-elementor-stub.php" "$WP/wp-content/mu-plugins/" && cp "$ET/page.php" "$ET/kit73.css" "$WP/wp-content/mu-plugins/kkew/"
	for W in 1280 390; do node "$ET/measure.js" "$URL/?kkew=all&ed=1&kit=1" /tmp/kkew-ci "$W" ci > /dev/null 2>&1; done
	check "all 24 widgets draw something in the editor preview (desktop and phone)" 'node -e '"'"'for (const w of [1280,390]) { const d=require("/tmp/kkew-ci/ci-"+w+".json"); if (d.cases.length!==24 || d.cases.some(c=>c.h<4)) process.exit(1); }'"'"''
	check "no widget makes a phone screen scroll sideways (390 px, theme with pill buttons)" 'node -e '"'"'const d=require("/tmp/kkew-ci/ci-390.json"); process.exit(d.docW<=390?0:1)'"'"''
	check "no JavaScript errors on the widget page" 'node -e '"'"'for (const w of [1280,390]) { const d=require("/tmp/kkew-ci/ci-"+w+".json"); if (d.errors.some(e=>!/favicon/.test(e))) process.exit(1); }'"'"''
	# Menu widget (3.33): a menu with a sub-menu, then desktop drop-downs and every phone panel type in a real browser.
	KKM=$(wpc menu create "KK smoke menu" --porcelain 2>/dev/null)
	if [ -n "$KKM" ]; then
		wpc menu item add-custom "$KKM" "Home" "$URL/" >/dev/null
		KKP=$(wpc menu item add-custom "$KKM" "Skin care" "#" --porcelain)
		wpc menu item add-custom "$KKM" "Face wash" "$URL/?p=1" --parent-id="$KKP" >/dev/null
		wpc menu item add-custom "$KKM" "Contact" "$URL/?p=2" >/dev/null
		check "menu widget: drop-downs, side / full-screen / drop-down panels, keyboard, no errors" "node '$ET/menu-test.js' '$URL' /tmp/kkew-menu > /tmp/kkew-menu.log 2>&1"
		wpc menu delete "$KKM" >/dev/null
	fi
	rm -rf "$WP/wp-content/mu-plugins/kk-elementor-stub.php" "$WP/wp-content/mu-plugins/kkew"
else
	echo "  (node 22 or Chrome not found: widget test skipped)"
fi
echo "== Deactivate / activate / uninstall"
wpc plugin deactivate kenakata-kit >/dev/null
check "crons cleared on deactivation" '! wpc cron event list --fields=hook --format=csv | grep -q "^kk_"'
wpc plugin activate kenakata-kit >/dev/null
check "activates again" 'wpc plugin is-active kenakata-kit'
wpc plugin deactivate kenakata-kit >/dev/null && wpc plugin uninstall kenakata-kit --skip-delete >/dev/null
check "uninstall keeps settings and license by default" 'wpc option get kk_settings >/dev/null 2>&1 && [ -n "$(wpc option get kk_license_key 2>/dev/null)" ]'
wpc plugin activate kenakata-kit >/dev/null && wpc option update kk_uninstall_wipe 1 >/dev/null
wpc plugin deactivate kenakata-kit >/dev/null && wpc plugin uninstall kenakata-kit --skip-delete >/dev/null
check "uninstall with 'delete all data' removes settings and license" '! wpc option get kk_settings >/dev/null 2>&1 && ! wpc option get kk_license_key >/dev/null 2>&1'
wpc plugin activate kenakata-kit >/dev/null

echo "== PHP log"
if [ -f "$WP/wp-content/debug.log" ] && grep -nE "PHP (Fatal error|Parse error|Warning|Notice|Deprecated).*kenakata-kit" "$WP/wp-content/debug.log"; then
	bad "PHP warnings/notices from the plugin (above)"
else
	ok "no PHP warnings or notices from the plugin"
fi

echo
echo "RESULT: $PASSES passed, $FAILS failed"
[ "$FAILS" = 0 ]
