# Elementor widget test (no Elementor needed)

A tiny stand-in for Elementor that renders every Kenakata widget with its default settings, so sizes, spacing
and phone/tablet layouts can be measured in headless Chrome.

Install on the local test WordPress (see dev/ci/smoke.sh for how it is built):
```
cp dev/elementor-test/kk-elementor-stub.php $WP/wp-content/mu-plugins/
mkdir -p $WP/wp-content/mu-plugins/kkew && cp dev/elementor-test/page.php dev/elementor-test/kit73.css $WP/wp-content/mu-plugins/kkew/
php -S localhost:8080 -t $WP &
for w in 1280 768 390; do node dev/elementor-test/measure.js "http://localhost:8080/?kkew=all&ed=1&kit=1" /tmp/kkew $w kit; done
```
URL options: `kkew=all` or a comma list of widget names (kk-products,…); `ed=1` editor-preview mode;
`kit=1` adds a real shop's Elementor Kit styles (pill buttons, big serif headings) to catch theme leaks;
`bn=1` shows the widgets in Bengali; `nohello=1` drops the Hello-theme base styles; `set={json}` overrides widget settings.
measure.js writes `<label>-<width>.png` (full page) and `.json` (overflow, small tap targets, tiny text, broken images, JS errors).
Never install the mu-plugin on a live site: it only activates with `?kkew=` but it is a test tool.
