<?php
/**
 * TEST ONLY: a tiny stand-in for Elementor so Kenakata Kit's widgets can be rendered with their default settings.
 * Page: /?kkew=kk-products,kk-brands&ed=1 (ed=1 = behave like the editor preview, so product widgets get a sample).
 */
namespace Elementor;
if ( empty( $_GET['kkew'] ) ) { return; }
define( 'ELEMENTOR_VERSION', '3.30.0' );
if ( ! empty( $_GET['bn'] ) ) { \add_filter( 'locale', function () { return 'bn_BD'; } ); } // Bengali test
class Controls_Manager {
	const TAB_CONTENT='content'; const TAB_STYLE='style'; const TAB_ADVANCED='advanced';
	const CHOOSE='choose'; const COLOR='color'; const DIMENSIONS='dimensions'; const HIDDEN='hidden'; const ICONS='icons';
	const NUMBER='number'; const RAW_HTML='raw_html'; const SELECT='select'; const SELECT2='select2'; const SLIDER='slider';
	const SWITCHER='switcher'; const TEXT='text'; const TEXTAREA='textarea'; const URL='url'; const HEADING='heading';
	const MEDIA='media'; const REPEATER='repeater';
}
class Group_Control_Typography { static function get_type(){ return 'typography'; } }
class Group_Control_Border { static function get_type(){ return 'border'; } }
class Group_Control_Box_Shadow { static function get_type(){ return 'box-shadow'; } }
class Icons_Manager { static function render_icon( $icon, $attr = array() ) {
	if ( is_array( $icon ) && ! empty( $icon['value'] ) && is_string( $icon['value'] ) ) {
		echo '<i class="' . esc_attr( $icon['value'] ) . '" aria-hidden="true" style="display:inline-block;width:1em;height:1em;background:currentColor;border-radius:2px"></i>';
	}
} }
class Repeater { public $c = array(); function add_control( $id, $a ) { $this->c[ $id ] = $a; } function get_controls() { return $this->c; } }
abstract class Widget_Base {
	public $kkc = array(); public $kk_section = ''; private static $n = 0; private $id;
	public $kk_overrides = array();
	function __construct() { $this->id = 'w' . ( ++self::$n ); $this->register_controls(); }
	function get_id() { return $this->id; }
	function start_controls_section( $id, $a = array() ) { $this->kk_section = $id; }
	function end_controls_section() {}
	function start_controls_tabs( $id, $a = array() ) {} function end_controls_tabs() {}
	function start_controls_tab( $id, $a = array() ) {} function end_controls_tab() {}
	function add_control( $id, $a ) { $a['section'] = $this->kk_section; $this->kkc[ $id ] = $a; }
	function add_responsive_control( $id, $a ) { $a['responsive'] = true; $this->add_control( $id, $a );
		foreach ( array( 'tablet', 'mobile' ) as $d ) { $b = $a; unset( $b['responsive'] ); $b['default'] = $a[ $d . '_default' ] ?? ''; $b['device'] = $d; $this->add_control( $id . '_' . $d, $b ); } }
	function add_group_control( $type, $a ) { $this->kkc[ $a['name'] . '__group' ] = array( 'type' => 'group:' . $type, 'selector' => $a['selector'] ?? '' ); }
	function get_settings_for_display( $k = null ) { $s = array();
		foreach ( $this->kkc as $id => $c ) { $s[ $id ] = $c['default'] ?? ''; }
		$s = array_merge( $s, $this->kk_overrides );
		return $k ? ( $s[ $k ] ?? null ) : $s; }
	function get_settings( $k = null ) { return $this->get_settings_for_display( $k ); }
	function kk_css() { $css = ''; $s = $this->get_settings_for_display(); $wrap = '.elementor-element-' . $this->id;
		foreach ( $this->kkc as $id => $c ) {
			if ( empty( $c['selectors'] ) ) { continue; }
			$v = $s[ $id ] ?? '';
			if ( '' === $v || null === $v || ( is_array( $v ) && '' === ( $v['size'] ?? ( $v['top'] ?? '' ) ) ) ) { continue; }
			if ( ! empty( $c['selectors_dictionary'] ) && is_scalar( $v ) && isset( $c['selectors_dictionary'][ $v ] ) ) { $v = $c['selectors_dictionary'][ $v ]; }
			foreach ( $c['selectors'] as $sel => $decl ) {
				$sel = str_replace( array( '{{WRAPPER}}', '{{ID}}' ), array( $wrap, $this->id ), $sel );
				if ( is_array( $v ) ) {
					$u = $v['unit'] ?? 'px';
					$decl = str_replace( array( '{{SIZE}}', '{{UNIT}}', '{{TOP}}', '{{RIGHT}}', '{{BOTTOM}}', '{{LEFT}}' ), array( $v['size'] ?? '', $u, $v['top'] ?? '', $v['right'] ?? '', $v['bottom'] ?? '', $v['left'] ?? '' ), $decl );
				} else { $decl = str_replace( '{{VALUE}}', $v, $decl ); }
				$rule = $sel . '{' . $decl . '}';
				$d = $c['device'] ?? '';
				$css .= 'tablet' === $d ? '@media(max-width:1024px){' . $rule . '}' : ( 'mobile' === $d ? '@media(max-width:767px){' . $rule . '}' : $rule );
			}
		}
		return $css; }
	function kk_html() { ob_start(); $this->render(); $h = ob_get_clean();
		return '<div class="elementor-element elementor-element-' . $this->id . ' elementor-widget elementor-widget-' . $this->get_name() . '" data-widget="' . esc_attr( $this->get_name() ) . '"><div class="elementor-widget-container">' . $h . '</div></div>'; }
	abstract protected function register_controls(); abstract protected function render();
	function get_name() { return ''; }
}
class KK_Editor { function is_edit_mode() { return false; } }
class KK_Preview { function is_preview_mode() { return ! empty( $_GET['ed'] ); } }
class Plugin { public static $instance; public $editor; public $preview; }
Plugin::$instance = new Plugin(); Plugin::$instance->editor = new KK_Editor(); Plugin::$instance->preview = new KK_Preview();

class KK_Manager { public $w = array(); function register( $w ) { $this->w[ $w->get_name() ] = $w; } function add_category() {} }

add_action( 'plugins_loaded', function () { do_action( 'elementor/loaded' ); }, 1 );
add_action( 'init', function () { do_action( 'elementor/init' ); }, 20 );
add_action( 'wp', function () {
	$m = new KK_Manager(); do_action( 'elementor/elements/categories_registered', $m ); do_action( 'elementor/widgets/register', $m );
	$GLOBALS['kkew_manager'] = $m;
} );
add_filter( 'template_include', function ( $t ) {
	return __DIR__ . '/kkew/page.php';
}, 999 );
