<?php
/**
 * Menu widget (3.33.0): a WordPress menu for desktop (horizontal or vertical, drop-downs on hover) and a menu button
 * for phones that opens a side panel (left / right), a full-screen menu or a drop-down. The panel can show a logo,
 * a notice, the live search, a call button, social links and a footer line.
 *
 * Speed: its stylesheet and its small script load only on pages that show this widget. Without JavaScript the
 * desktop menu still works (drop-downs open on hover and keyboard focus).
 */

defined( 'ABSPATH' ) || exit;

use Elementor\Controls_Manager;
use Elementor\Group_Control_Typography;
use Elementor\Group_Control_Border;
use Elementor\Group_Control_Box_Shadow;

class KK_EW_Menu extends KK_EW_Base {
	public function get_name() { return 'kk-menu'; }
	public function get_title() { return __( 'Menu (desktop + mobile)', 'kenakata-kit' ); }
	public function get_icon() { return 'eicon-nav-menu'; }
	public function get_keywords() { return array( 'menu', 'nav', 'navigation', 'mobile menu', 'hamburger', 'off canvas', 'header', 'kenakata', 'মেনু' ); }
	public function get_script_depends() { return array( 'kenakata-kit-menu' ); }
	public function get_style_depends() { return array(); }

	/** Menus to choose from: id => name. */
	private function menu_options() {
		$out = array();
		foreach ( (array) wp_get_nav_menus() as $m ) {
			if ( is_object( $m ) && isset( $m->term_id ) ) {
				$out[ $m->term_id ] = $m->name;
			}
		}
		return $out;
	}

	protected function register_controls() {
		$menus = $this->menu_options();

		/* ---------------- Content: menu */
		$this->start_controls_section( 'content', array( 'label' => __( 'Menu', 'kenakata-kit' ) ) );
		$this->help_box( __( 'Menu (desktop + mobile)', 'kenakata-kit' ), __( 'Shows a menu from Appearance → Menus. On phones (or the screens you choose) a menu button opens it as a side panel, a full-screen menu or a drop-down, which can also show your logo, a notice, search, a call button and social links.', 'kenakata-kit' ) );
		$this->add_control( 'menu', array(
			'label'       => __( 'Menu', 'kenakata-kit' ),
			'type'        => Controls_Manager::SELECT,
			'options'     => $menus,
			'default'     => $menus ? (string) key( $menus ) : '',
			'description' => $menus ? __( 'Edit the links in Appearance → Menus.', 'kenakata-kit' ) : __( 'No menu yet: create one in Appearance → Menus.', 'kenakata-kit' ),
		) );
		$this->add_control( 'desktop_layout', array(
			'label'   => __( 'Desktop menu', 'kenakata-kit' ),
			'type'    => Controls_Manager::SELECT,
			'default' => 'horizontal',
			'options' => array(
				'horizontal' => __( 'Horizontal (links in a row)', 'kenakata-kit' ),
				'vertical'   => __( 'Vertical (links in a column)', 'kenakata-kit' ),
				'none'       => __( 'Menu button only', 'kenakata-kit' ),
			),
		) );
		$this->add_control( 'breakpoint', array(
			'label'       => __( 'Show the menu button on', 'kenakata-kit' ),
			'type'        => Controls_Manager::SELECT,
			'default'     => 'mobile',
			'options'     => array(
				'mobile' => __( 'Phones (narrower than 768px)', 'kenakata-kit' ),
				'tablet' => __( 'Phones and tablets (narrower than 1025px)', 'kenakata-kit' ),
				'all'    => __( 'All screens', 'kenakata-kit' ),
				'none'   => __( 'Never (desktop menu everywhere)', 'kenakata-kit' ),
			),
			'description' => __( 'On these screens the desktop menu is hidden and the menu button is shown.', 'kenakata-kit' ),
		) );
		$this->add_control( 'sub_arrow', array( 'label' => __( 'Arrow next to links with a sub-menu', 'kenakata-kit' ), 'type' => Controls_Manager::SWITCHER, 'default' => 'yes' ) );
		$this->add_responsive_control( 'align', array(
			'label'                => __( 'Alignment', 'kenakata-kit' ),
			'type'                 => Controls_Manager::CHOOSE,
			'options'              => array(
				'flex-start' => array( 'title' => __( 'Left', 'kenakata-kit' ), 'icon' => 'eicon-text-align-left' ),
				'center'     => array( 'title' => __( 'Center', 'kenakata-kit' ), 'icon' => 'eicon-text-align-center' ),
				'flex-end'   => array( 'title' => __( 'Right', 'kenakata-kit' ), 'icon' => 'eicon-text-align-right' ),
			),
			'selectors'            => array( '{{WRAPPER}} .kk-menu' => 'justify-content: {{VALUE}};', '{{WRAPPER}} .kk-menu__nav > .kk-menu__list' => 'justify-content: {{VALUE}};' ),
		) );
		$this->end_controls_section();

		/* ---------------- Content: menu button */
		$this->start_controls_section( 'toggle_content', array( 'label' => __( 'Menu button', 'kenakata-kit' ) ) );
		$this->add_control( 'toggle_text', array( 'label' => __( 'Text next to the icon (optional)', 'kenakata-kit' ), 'type' => Controls_Manager::TEXT, 'default' => '', 'placeholder' => __( 'Menu', 'kenakata-kit' ) ) );
		$this->add_control( 'toggle_icon', array( 'label' => __( 'Icon (optional)', 'kenakata-kit' ), 'type' => Controls_Manager::ICONS, 'default' => array( 'value' => '', 'library' => '' ), 'description' => __( 'Leave empty for the usual three lines.', 'kenakata-kit' ) ) );
		$this->end_controls_section();

		/* ---------------- Content: panel */
		$this->start_controls_section( 'panel_content', array( 'label' => __( 'Mobile menu panel', 'kenakata-kit' ) ) );
		$this->add_control( 'panel_type', array(
			'label'   => __( 'How it opens', 'kenakata-kit' ),
			'type'    => Controls_Manager::SELECT,
			'default' => 'left',
			'options' => array(
				'left'  => __( 'Slide in from the left', 'kenakata-kit' ),
				'right' => __( 'Slide in from the right', 'kenakata-kit' ),
				'full'  => __( 'Full screen', 'kenakata-kit' ),
				'drop'  => __( 'Drop down below the header', 'kenakata-kit' ),
			),
		) );
		$this->add_control( 'show_logo', array( 'label' => __( 'Show a logo at the top', 'kenakata-kit' ), 'type' => Controls_Manager::SWITCHER, 'default' => 'yes', 'separator' => 'before' ) );
		$this->add_control( 'logo', array( 'label' => __( 'Logo', 'kenakata-kit' ), 'type' => Controls_Manager::MEDIA, 'default' => array( 'url' => '', 'id' => '' ), 'description' => __( 'Empty = the site logo (Site Settings → Site Identity).', 'kenakata-kit' ), 'condition' => array( 'show_logo' => 'yes' ) ) );
		$this->add_control( 'panel_title', array( 'label' => __( 'Title (optional)', 'kenakata-kit' ), 'type' => Controls_Manager::TEXT, 'default' => '', 'description' => __( 'Shown at the top when there is no logo.', 'kenakata-kit' ) ) );
		$this->add_control( 'notice', array( 'label' => __( 'Notice (optional)', 'kenakata-kit' ), 'type' => Controls_Manager::TEXTAREA, 'rows' => 3, 'default' => '', 'placeholder' => __( 'Free delivery on orders over ৳999', 'kenakata-kit' ), 'separator' => 'before' ) );
		$this->add_control( 'notice_link', array( 'label' => __( 'Notice link (optional)', 'kenakata-kit' ), 'type' => Controls_Manager::URL, 'default' => array( 'url' => '' ), 'condition' => array( 'notice!' => '' ) ) );
		$this->add_control( 'show_search', array( 'label' => __( 'Show live search', 'kenakata-kit' ), 'type' => Controls_Manager::SWITCHER, 'default' => '', 'description' => __( 'Needs Kenakata Kit → Live search switched on.', 'kenakata-kit' ) ) );
		$this->add_control( 'phone', array( 'label' => __( 'Call button number (optional)', 'kenakata-kit' ), 'type' => Controls_Manager::TEXT, 'default' => '', 'placeholder' => '01XXXXXXXXX', 'separator' => 'before' ) );
		$this->add_control( 'phone_text', array( 'label' => __( 'Call button text', 'kenakata-kit' ), 'type' => Controls_Manager::TEXT, 'default' => __( 'Call to order', 'kenakata-kit' ), 'condition' => array( 'phone!' => '' ) ) );
		if ( class_exists( '\Elementor\Repeater' ) ) {
			$rep = new \Elementor\Repeater();
			$rep->add_control( 'icon', array( 'label' => __( 'Icon', 'kenakata-kit' ), 'type' => Controls_Manager::ICONS, 'default' => array( 'value' => 'fab fa-facebook-f', 'library' => 'fa-brands' ) ) );
			$rep->add_control( 'label', array( 'label' => __( 'Name (for screen readers)', 'kenakata-kit' ), 'type' => Controls_Manager::TEXT, 'default' => 'Facebook' ) );
			$rep->add_control( 'link', array( 'label' => __( 'Link', 'kenakata-kit' ), 'type' => Controls_Manager::URL, 'default' => array( 'url' => '' ), 'placeholder' => 'https://' ) );
			$this->add_control( 'socials', array(
				'label'       => __( 'Social links', 'kenakata-kit' ),
				'type'        => Controls_Manager::REPEATER,
				'fields'      => $rep->get_controls(),
				'default'     => array(),
				'title_field' => '{{{ label }}}',
				'separator'   => 'before',
			) );
		}
		$this->add_control( 'footer_text', array( 'label' => __( 'Text at the bottom (optional)', 'kenakata-kit' ), 'type' => Controls_Manager::TEXTAREA, 'rows' => 2, 'default' => '', 'separator' => 'before' ) );
		$this->add_control( 'close_on_click', array( 'label' => __( 'Close the panel when a link is tapped', 'kenakata-kit' ), 'type' => Controls_Manager::SWITCHER, 'default' => 'yes' ) );
		$this->add_control( 'editor_open', array( 'label' => __( 'Keep the panel open while editing', 'kenakata-kit' ), 'type' => Controls_Manager::SWITCHER, 'default' => '', 'description' => __( 'Only in the editor, so you can see every style change. Visitors never see this.', 'kenakata-kit' ) ) );
		$this->end_controls_section();

		/* ---------------- Style: desktop links */
		$this->start_controls_section( 'nav_style', array( 'label' => __( 'Desktop menu: links', 'kenakata-kit' ), 'tab' => Controls_Manager::TAB_STYLE, 'condition' => array( 'desktop_layout!' => 'none' ) ) );
		$this->add_group_control( Group_Control_Typography::get_type(), array( 'name' => 'nav_typo', 'label' => __( 'Typography', 'kenakata-kit' ), 'selector' => '{{WRAPPER}} .kk-menu__nav > .kk-menu__list > li > a' ) );
		$this->add_control( 'nav_color', array( 'label' => __( 'Colour', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => array( '{{WRAPPER}} .kk-menu__nav > .kk-menu__list > li > a' => 'color: {{VALUE}};' ) ) );
		$this->add_control( 'nav_color_h', array( 'label' => __( 'Hover colour', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => array( '{{WRAPPER}} .kk-menu__nav > .kk-menu__list > li > a:hover, {{WRAPPER}} .kk-menu__nav > .kk-menu__list > li > a:focus-visible' => 'color: {{VALUE}};' ) ) );
		$this->add_control( 'nav_bg_h', array( 'label' => __( 'Hover background', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => array( '{{WRAPPER}} .kk-menu__nav > .kk-menu__list > li > a:hover, {{WRAPPER}} .kk-menu__nav > .kk-menu__list > li > a:focus-visible' => 'background-color: {{VALUE}};' ) ) );
		$this->add_control( 'nav_color_a', array( 'label' => __( 'Current page colour', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => array( '{{WRAPPER}} .kk-menu__nav > .kk-menu__list > li.current-menu-item > a, {{WRAPPER}} .kk-menu__nav > .kk-menu__list > li.current-menu-ancestor > a' => 'color: {{VALUE}};' ) ) );
		$this->add_responsive_control( 'nav_pad', array( 'label' => __( 'Link padding', 'kenakata-kit' ), 'type' => Controls_Manager::DIMENSIONS, 'size_units' => array( 'px', 'em' ), 'selectors' => array( '{{WRAPPER}} .kk-menu__nav > .kk-menu__list > li > a' => 'padding: {{TOP}}{{UNIT}} {{RIGHT}}{{UNIT}} {{BOTTOM}}{{UNIT}} {{LEFT}}{{UNIT}};' ) ) );
		$this->add_responsive_control( 'nav_gap', array( 'label' => __( 'Space between links', 'kenakata-kit' ), 'type' => Controls_Manager::SLIDER, 'range' => array( 'px' => array( 'min' => 0, 'max' => 60 ) ), 'selectors' => array( '{{WRAPPER}} .kk-menu__nav > .kk-menu__list' => 'gap: {{SIZE}}{{UNIT}};' ) ) );
		$this->add_responsive_control( 'nav_radius', array( 'label' => __( 'Link corner radius', 'kenakata-kit' ), 'type' => Controls_Manager::SLIDER, 'range' => array( 'px' => array( 'min' => 0, 'max' => 30 ) ), 'selectors' => array( '{{WRAPPER}} .kk-menu__nav > .kk-menu__list > li > a' => 'border-radius: {{SIZE}}{{UNIT}};' ) ) );
		$this->end_controls_section();

		$this->start_controls_section( 'drop_style', array( 'label' => __( 'Desktop menu: drop-downs', 'kenakata-kit' ), 'tab' => Controls_Manager::TAB_STYLE, 'condition' => array( 'desktop_layout!' => 'none' ) ) );
		$this->add_control( 'drop_bg', array( 'label' => __( 'Background', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => array( '{{WRAPPER}} .kk-menu__nav .sub-menu' => 'background-color: {{VALUE}};' ) ) );
		$this->add_group_control( Group_Control_Typography::get_type(), array( 'name' => 'drop_typo', 'label' => __( 'Typography', 'kenakata-kit' ), 'selector' => '{{WRAPPER}} .kk-menu__nav .sub-menu a' ) );
		$this->add_control( 'drop_color', array( 'label' => __( 'Link colour', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => array( '{{WRAPPER}} .kk-menu__nav .sub-menu a' => 'color: {{VALUE}};' ) ) );
		$this->add_control( 'drop_color_h', array( 'label' => __( 'Hover colour', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => array( '{{WRAPPER}} .kk-menu__nav .sub-menu a:hover, {{WRAPPER}} .kk-menu__nav .sub-menu a:focus-visible' => 'color: {{VALUE}};' ) ) );
		$this->add_control( 'drop_bg_h', array( 'label' => __( 'Hover background', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => array( '{{WRAPPER}} .kk-menu__nav .sub-menu a:hover, {{WRAPPER}} .kk-menu__nav .sub-menu a:focus-visible' => 'background-color: {{VALUE}};' ) ) );
		$this->add_responsive_control( 'drop_width', array( 'label' => __( 'Width', 'kenakata-kit' ), 'type' => Controls_Manager::SLIDER, 'range' => array( 'px' => array( 'min' => 140, 'max' => 400 ) ), 'selectors' => array( '{{WRAPPER}} .kk-menu__nav .sub-menu' => 'min-width: {{SIZE}}{{UNIT}};' ) ) );
		$this->add_group_control( Group_Control_Border::get_type(), array( 'name' => 'drop_border', 'label' => __( 'Border', 'kenakata-kit' ), 'selector' => '{{WRAPPER}} .kk-menu__nav .sub-menu' ) );
		$this->add_responsive_control( 'drop_radius', array( 'label' => __( 'Corner radius', 'kenakata-kit' ), 'type' => Controls_Manager::SLIDER, 'range' => array( 'px' => array( 'min' => 0, 'max' => 24 ) ), 'selectors' => array( '{{WRAPPER}} .kk-menu__nav .sub-menu' => 'border-radius: {{SIZE}}{{UNIT}};' ) ) );
		$this->add_group_control( Group_Control_Box_Shadow::get_type(), array( 'name' => 'drop_shadow', 'label' => __( 'Shadow', 'kenakata-kit' ), 'selector' => '{{WRAPPER}} .kk-menu__nav .sub-menu' ) );
		$this->end_controls_section();

		/* ---------------- Style: menu button */
		$this->start_controls_section( 'toggle_style', array( 'label' => __( 'Menu button', 'kenakata-kit' ), 'tab' => Controls_Manager::TAB_STYLE ) );
		$this->add_responsive_control( 'toggle_size', array( 'label' => __( 'Icon size', 'kenakata-kit' ), 'type' => Controls_Manager::SLIDER, 'range' => array( 'px' => array( 'min' => 14, 'max' => 48 ) ), 'selectors' => array( '{{WRAPPER}} .kk-menu__toggle svg, {{WRAPPER}} .kk-menu__toggle i' => 'width: {{SIZE}}{{UNIT}}; height: {{SIZE}}{{UNIT}}; font-size: {{SIZE}}{{UNIT}};' ) ) );
		$this->add_control( 'toggle_color', array( 'label' => __( 'Colour', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => array( '{{WRAPPER}} .kk-menu__toggle' => 'color: {{VALUE}};', '{{WRAPPER}} .kk-menu__toggle svg' => 'fill: currentColor;' ) ) );
		$this->add_control( 'toggle_bg', array( 'label' => __( 'Background', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => array( '{{WRAPPER}} .kk-menu__toggle' => 'background-color: {{VALUE}};' ) ) );
		$this->add_control( 'toggle_color_h', array( 'label' => __( 'Hover colour', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => array( '{{WRAPPER}} .kk-menu__toggle:hover, {{WRAPPER}} .kk-menu__toggle:focus-visible' => 'color: {{VALUE}};' ) ) );
		$this->add_control( 'toggle_bg_h', array( 'label' => __( 'Hover background', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => array( '{{WRAPPER}} .kk-menu__toggle:hover, {{WRAPPER}} .kk-menu__toggle:focus-visible' => 'background-color: {{VALUE}};' ) ) );
		$this->add_responsive_control( 'toggle_pad', array( 'label' => __( 'Padding', 'kenakata-kit' ), 'type' => Controls_Manager::SLIDER, 'range' => array( 'px' => array( 'min' => 0, 'max' => 24 ) ), 'selectors' => array( '{{WRAPPER}} .kk-menu__toggle' => 'padding: {{SIZE}}{{UNIT}};' ) ) );
		$this->add_responsive_control( 'toggle_radius', array( 'label' => __( 'Corner radius', 'kenakata-kit' ), 'type' => Controls_Manager::SLIDER, 'range' => array( 'px' => array( 'min' => 0, 'max' => 50 ) ), 'selectors' => array( '{{WRAPPER}} .kk-menu__toggle' => 'border-radius: {{SIZE}}{{UNIT}};' ) ) );
		$this->add_group_control( Group_Control_Typography::get_type(), array( 'name' => 'toggle_typo', 'label' => __( 'Text typography', 'kenakata-kit' ), 'selector' => '{{WRAPPER}} .kk-menu__toggle-text', 'condition' => array( 'toggle_text!' => '' ) ) );
		$this->end_controls_section();

		/* ---------------- Style: panel. The panel is moved to <body> on the site (so a sticky header cannot hide it):
		   its styles use the panel's own class, and colours are CSS variables so theme button/link styles never win. */
		$p = '.kk-menu-panel.kk-menu-panel-{{ID}}';
		$v = function ( $var ) use ( $p ) { return array( $p => $var . ': {{VALUE}};' ); };
		$this->start_controls_section( 'panel_style', array( 'label' => __( 'Mobile panel', 'kenakata-kit' ), 'tab' => Controls_Manager::TAB_STYLE ) );
		$this->add_responsive_control( 'panel_width', array( 'label' => __( 'Width (side panel)', 'kenakata-kit' ), 'type' => Controls_Manager::SLIDER, 'size_units' => array( 'px', 'vw' ), 'range' => array( 'px' => array( 'min' => 220, 'max' => 600 ), 'vw' => array( 'min' => 50, 'max' => 100 ) ), 'selectors' => array( $p => '--kk-mp-w: {{SIZE}}{{UNIT}};' ), 'condition' => array( 'panel_type' => array( 'left', 'right' ) ) ) );
		$this->add_control( 'panel_bg', array( 'label' => __( 'Background', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => $v( '--kk-mp-bg' ) ) );
		$this->add_control( 'panel_text', array( 'label' => __( 'Text colour', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => $v( '--kk-mp-text' ) ) );
		$this->add_control( 'panel_overlay', array( 'label' => __( 'Page overlay colour', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => $v( '--kk-mp-overlay' ) ) );
		$this->add_responsive_control( 'panel_pad', array( 'label' => __( 'Padding', 'kenakata-kit' ), 'type' => Controls_Manager::DIMENSIONS, 'size_units' => array( 'px', 'em' ), 'selectors' => array( $p . ' .kk-menu-panel__body' => 'padding: {{TOP}}{{UNIT}} {{RIGHT}}{{UNIT}} {{BOTTOM}}{{UNIT}} {{LEFT}}{{UNIT}};' ) ) );
		$this->add_control( 'panel_speed', array( 'label' => __( 'Opening speed (ms)', 'kenakata-kit' ), 'type' => Controls_Manager::SLIDER, 'range' => array( 'px' => array( 'min' => 0, 'max' => 800, 'step' => 50 ) ), 'selectors' => array( $p => '--kk-mp-speed: {{SIZE}}ms;' ) ) );
		$this->add_group_control( Group_Control_Box_Shadow::get_type(), array( 'name' => 'panel_shadow', 'label' => __( 'Shadow', 'kenakata-kit' ), 'selector' => $p . ' .kk-menu-panel__box' ) );
		$this->add_control( 'panel_head_h', array( 'label' => __( 'Top bar', 'kenakata-kit' ), 'type' => Controls_Manager::HEADING, 'separator' => 'before' ) );
		$this->add_control( 'head_bg', array( 'label' => __( 'Top bar background', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => $v( '--kk-mp-head-bg' ) ) );
		$this->add_responsive_control( 'logo_w', array( 'label' => __( 'Logo width', 'kenakata-kit' ), 'type' => Controls_Manager::SLIDER, 'range' => array( 'px' => array( 'min' => 40, 'max' => 260 ) ), 'selectors' => array( $p . ' .kk-menu-panel__logo img' => 'width: {{SIZE}}{{UNIT}};' ) ) );
		$this->add_control( 'close_color', array( 'label' => __( 'Close (×) colour', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => $v( '--kk-mp-close' ) ) );
		$this->add_control( 'close_bg', array( 'label' => __( 'Close (×) background', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => $v( '--kk-mp-close-bg' ) ) );
		$this->add_group_control( Group_Control_Typography::get_type(), array( 'name' => 'title_typo', 'label' => __( 'Title typography', 'kenakata-kit' ), 'selector' => $p . ' .kk-menu-panel__title' ) );
		$this->end_controls_section();

		$this->start_controls_section( 'panel_links_style', array( 'label' => __( 'Mobile panel: links', 'kenakata-kit' ), 'tab' => Controls_Manager::TAB_STYLE ) );
		$this->add_group_control( Group_Control_Typography::get_type(), array( 'name' => 'plink_typo', 'label' => __( 'Typography', 'kenakata-kit' ), 'selector' => $p . ' .kk-menu-panel__list > li > a' ) );
		$this->add_control( 'plink_color', array( 'label' => __( 'Colour', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => $v( '--kk-mp-link' ) ) );
		$this->add_control( 'plink_color_h', array( 'label' => __( 'Hover colour', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => $v( '--kk-mp-link-h' ) ) );
		$this->add_control( 'plink_bg_h', array( 'label' => __( 'Hover background', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => $v( '--kk-mp-link-bg-h' ) ) );
		$this->add_control( 'plink_color_a', array( 'label' => __( 'Current page colour', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => $v( '--kk-mp-link-a' ) ) );
		$this->add_control( 'plink_divider', array( 'label' => __( 'Line between links', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => $v( '--kk-mp-line' ) ) );
		$this->add_responsive_control( 'plink_pad', array( 'label' => __( 'Link height (space above / below)', 'kenakata-kit' ), 'type' => Controls_Manager::SLIDER, 'range' => array( 'px' => array( 'min' => 4, 'max' => 28 ) ), 'selectors' => array( $p . ' .kk-menu-panel__list a' => 'padding-top: {{SIZE}}{{UNIT}}; padding-bottom: {{SIZE}}{{UNIT}};' ) ) );
		$this->add_group_control( Group_Control_Typography::get_type(), array( 'name' => 'psub_typo', 'label' => __( 'Sub-menu typography', 'kenakata-kit' ), 'selector' => $p . ' .kk-menu-panel__list .sub-menu a', 'separator' => 'before' ) );
		$this->add_control( 'psub_bg', array( 'label' => __( 'Sub-menu background', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => $v( '--kk-mp-sub-bg' ) ) );
		$this->end_controls_section();

		$this->start_controls_section( 'notice_style', array( 'label' => __( 'Mobile panel: notice', 'kenakata-kit' ), 'tab' => Controls_Manager::TAB_STYLE, 'condition' => array( 'notice!' => '' ) ) );
		$this->add_control( 'notice_bg', array( 'label' => __( 'Background', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => $v( '--kk-mp-notice-bg' ) ) );
		$this->add_control( 'notice_color', array( 'label' => __( 'Colour', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => $v( '--kk-mp-notice-c' ) ) );
		$this->add_group_control( Group_Control_Typography::get_type(), array( 'name' => 'notice_typo', 'label' => __( 'Typography', 'kenakata-kit' ), 'selector' => $p . ' .kk-menu-panel__notice' ) );
		$this->add_responsive_control( 'notice_radius', array( 'label' => __( 'Corner radius', 'kenakata-kit' ), 'type' => Controls_Manager::SLIDER, 'range' => array( 'px' => array( 'min' => 0, 'max' => 24 ) ), 'selectors' => array( $p . ' .kk-menu-panel__notice' => 'border-radius: {{SIZE}}{{UNIT}};' ) ) );
		$this->end_controls_section();

		$this->start_controls_section( 'extras_style', array( 'label' => __( 'Mobile panel: call button & social links', 'kenakata-kit' ), 'tab' => Controls_Manager::TAB_STYLE ) );
		$this->add_control( 'call_bg', array( 'label' => __( 'Call button background', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => $v( '--kk-mp-call-bg' ) ) );
		$this->add_control( 'call_color', array( 'label' => __( 'Call button text colour', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => $v( '--kk-mp-call-c' ) ) );
		$this->add_responsive_control( 'social_size', array( 'label' => __( 'Social icon size', 'kenakata-kit' ), 'type' => Controls_Manager::SLIDER, 'range' => array( 'px' => array( 'min' => 12, 'max' => 40 ) ), 'separator' => 'before', 'selectors' => array( $p => '--kk-mp-soc-size: {{SIZE}}{{UNIT}};' ) ) );
		$this->add_control( 'social_color', array( 'label' => __( 'Social icon colour', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => $v( '--kk-mp-soc-c' ) ) );
		$this->add_control( 'social_bg', array( 'label' => __( 'Social icon background', 'kenakata-kit' ), 'type' => Controls_Manager::COLOR, 'selectors' => $v( '--kk-mp-soc-bg' ) ) );
		$this->add_group_control( Group_Control_Typography::get_type(), array( 'name' => 'foot_typo', 'label' => __( 'Bottom text typography', 'kenakata-kit' ), 'selector' => $p . ' .kk-menu-panel__foot', 'separator' => 'before' ) );
		$this->end_controls_section();
	}

	/** The chosen menu's HTML, or '' when there is none. Item ids are left out (the menu is printed twice). */
	private function menu_html( $menu_id, $class ) {
		if ( ! $menu_id || ! is_nav_menu( $menu_id ) ) {
			return '';
		}
		$no_id = function () { return ''; };
		add_filter( 'nav_menu_item_id', $no_id, 99 );
		$html = wp_nav_menu( array(
			'menu'        => $menu_id,
			'container'   => false,
			'menu_class'  => $class,
			'menu_id'     => '',
			'items_wrap'  => '<ul class="%2$s">%3$s</ul>',
			'fallback_cb' => '__return_empty_string',
			'depth'       => 3,
			'echo'        => false,
		) );
		remove_filter( 'nav_menu_item_id', $no_id, 99 );
		return is_string( $html ) ? $html : '';
	}

	protected function render() {
		$s       = $this->get_settings_for_display();
		$menu_id = absint( $s['menu'] ?? 0 );
		$editor  = kk_is_editor();
		$type    = in_array( $s['panel_type'] ?? '', array( 'left', 'right', 'full', 'drop' ), true ) ? $s['panel_type'] : 'left';
		$bp      = in_array( $s['breakpoint'] ?? '', array( 'mobile', 'tablet', 'all', 'none' ), true ) ? $s['breakpoint'] : 'mobile';
		$layout  = in_array( $s['desktop_layout'] ?? '', array( 'horizontal', 'vertical', 'none' ), true ) ? $s['desktop_layout'] : 'horizontal';
		$nav     = 'none' !== $layout ? $this->menu_html( $menu_id, 'kk-menu__list' ) : '';
		$list    = $this->menu_html( $menu_id, 'kk-menu-panel__list' );
		if ( '' === $list && '' === $nav ) {
			$this->editor_note( __( 'Choose a menu (create one in Appearance → Menus).', 'kenakata-kit' ) );
			return;
		}
		wp_enqueue_script( 'kenakata-kit-menu' );
		$pid   = 'kk-menu-' . $this->get_id();
		$label = '' !== trim( (string) ( $s['toggle_text'] ?? '' ) ) ? $s['toggle_text'] : __( 'Menu', 'kenakata-kit' );
		$open  = $editor && 'yes' === ( $s['editor_open'] ?? '' );
		$s['panel_type'] = $type;

		$classes = array( 'kk-menu', 'kk-menu--' . $layout, 'kk-menu--bp-' . $bp, 'kk-menu--' . $type );
		if ( 'yes' === ( $s['sub_arrow'] ?? 'yes' ) ) {
			$classes[] = 'kk-menu--arrows';
		}
		echo kk_need_css( 'menu' ); // phpcs:ignore WordPress.Security.EscapeOutput.OutputNotEscaped -- a <link> built from our own URL
		echo '<div class="' . esc_attr( implode( ' ', $classes ) ) . '" data-kk-menu="' . esc_attr( $pid ) . '"' . ( 'yes' === ( $s['close_on_click'] ?? 'yes' ) ? ' data-kk-close-click' : '' ) . '>';
		if ( '' !== $nav ) {
			echo '<nav class="kk-menu__nav" aria-label="' . esc_attr( $label ) . '">' . $nav . '</nav>'; // phpcs:ignore WordPress.Security.EscapeOutput.OutputNotEscaped -- wp_nav_menu output
		}
		if ( 'none' !== $bp && '' !== $list ) {
			echo '<button type="button" class="kk-menu__toggle" aria-expanded="' . ( $open ? 'true' : 'false' ) . '" aria-controls="' . esc_attr( $pid ) . '"' . ( '' === trim( (string) ( $s['toggle_text'] ?? '' ) ) ? ' aria-label="' . esc_attr( $label ) . '"' : '' ) . '>';
			if ( ! empty( $s['toggle_icon']['value'] ) ) {
				\Elementor\Icons_Manager::render_icon( $s['toggle_icon'], array( 'aria-hidden' => 'true' ) );
			} else {
				echo kk_icon( 'menu' ); // phpcs:ignore WordPress.Security.EscapeOutput.OutputNotEscaped -- static SVG
			}
			if ( '' !== trim( (string) ( $s['toggle_text'] ?? '' ) ) ) {
				echo '<span class="kk-menu__toggle-text">' . esc_html( $s['toggle_text'] ) . '</span>';
			}
			echo '</button>';
			echo $this->panel_html( $s, $pid, $list, $open ); // phpcs:ignore WordPress.Security.EscapeOutput.OutputNotEscaped -- escaped inside
		}
		echo '</div>';
	}

	/** The mobile panel (dialog). Hidden until the menu button opens it. */
	private function panel_html( array $s, $pid, $list, $open ) {
		$logo = '';
		if ( 'yes' === ( $s['show_logo'] ?? 'yes' ) ) {
			$logo_id = absint( $s['logo']['id'] ?? 0 );
			if ( ! $logo_id ) {
				$logo_id = absint( get_theme_mod( 'custom_logo' ) );
			}
			$img = $logo_id ? wp_get_attachment_image( $logo_id, 'medium', false, array( 'class' => 'kk-menu-panel__logo-img', 'loading' => 'lazy', 'alt' => get_bloginfo( 'name' ) ) ) : '';
			if ( '' === $img && ! empty( $s['logo']['url'] ) ) {
				$img = '<img class="kk-menu-panel__logo-img" src="' . esc_url( $s['logo']['url'] ) . '" alt="' . esc_attr( get_bloginfo( 'name' ) ) . '" loading="lazy">';
			}
			if ( '' !== $img ) {
				$logo = '<a class="kk-menu-panel__logo" href="' . esc_url( home_url( '/' ) ) . '">' . $img . '</a>';
			}
		}
		$title = trim( (string) ( $s['panel_title'] ?? '' ) );
		$head  = '' !== $logo ? $logo : ( '' !== $title ? '<span class="kk-menu-panel__title">' . esc_html( $title ) . '</span>' : '<span class="kk-menu-panel__title">' . esc_html( get_bloginfo( 'name' ) ) . '</span>' );

		$out  = '<div class="kk-menu-panel kk-menu-panel-' . esc_attr( $this->get_id() ) . ' kk-menu-panel--' . esc_attr( $s['panel_type'] ?? 'left' ) . ( $open ? ' is-open is-editor-open' : '' ) . '" id="' . esc_attr( $pid ) . '" data-kk-sub-label="' . esc_attr__( 'show or hide the sub-menu', 'kenakata-kit' ) . '"' . ( $open ? '' : ' hidden' ) . '>';
		$out .= '<div class="kk-menu-panel__overlay" data-kk-menu-close></div>';
		$out .= '<div class="kk-menu-panel__box" role="dialog" aria-modal="true" aria-label="' . esc_attr__( 'Menu', 'kenakata-kit' ) . '" tabindex="-1">';
		$out .= '<div class="kk-menu-panel__head">' . $head . '<button type="button" class="kk-menu-panel__close" data-kk-menu-close aria-label="' . esc_attr__( 'Close menu', 'kenakata-kit' ) . '">' . kk_icon( 'close' ) . '</button></div>';
		$out .= '<div class="kk-menu-panel__body">';
		$notice = trim( (string) ( $s['notice'] ?? '' ) );
		if ( '' !== $notice ) {
			$url  = esc_url( $s['notice_link']['url'] ?? '' );
			$text = nl2br( esc_html( $notice ) );
			$out .= '<div class="kk-menu-panel__notice">' . ( '' !== $url ? '<a href="' . $url . '"' . ( ! empty( $s['notice_link']['is_external'] ) ? ' target="_blank" rel="noopener"' : '' ) . '>' . $text . '</a>' : $text ) . '</div>';
		}
		if ( 'yes' === ( $s['show_search'] ?? '' ) && kk_opt( 'search_enable' ) && function_exists( 'kk_live_search_shortcode' ) ) {
			$out .= '<div class="kk-menu-panel__search">' . kk_live_search_shortcode( array( 'mode' => 'bar' ) ) . '</div>';
		}
		$out .= '<nav aria-label="' . esc_attr__( 'Menu', 'kenakata-kit' ) . '">' . $list . '</nav>';
		$phone = kk_clean_phone( (string) ( $s['phone'] ?? '' ) );
		if ( '' !== $phone ) {
			$out .= '<a class="kk-menu-panel__call" href="tel:' . esc_attr( $phone ) . '">' . kk_icon( 'phone' ) . '<span>' . esc_html( '' !== trim( (string) ( $s['phone_text'] ?? '' ) ) ? $s['phone_text'] : $phone ) . '</span></a>';
		}
		$social = '';
		foreach ( (array) ( $s['socials'] ?? array() ) as $row ) {
			$url = esc_url( $row['link']['url'] ?? '' );
			if ( '' === $url ) {
				continue;
			}
			ob_start();
			if ( ! empty( $row['icon']['value'] ) ) {
				\Elementor\Icons_Manager::render_icon( $row['icon'], array( 'aria-hidden' => 'true' ) );
			}
			$icon    = ob_get_clean();
			$name    = trim( (string) ( $row['label'] ?? '' ) );
			$social .= '<a href="' . $url . '" target="_blank" rel="noopener"' . ( '' !== $name ? ' aria-label="' . esc_attr( $name ) . '"' : '' ) . '>' . ( '' !== $icon ? $icon : esc_html( $name ) ) . '</a>';
		}
		if ( '' !== $social ) {
			$out .= '<div class="kk-menu-panel__social">' . $social . '</div>';
		}
		$foot = trim( (string) ( $s['footer_text'] ?? '' ) );
		if ( '' !== $foot ) {
			$out .= '<div class="kk-menu-panel__foot">' . nl2br( esc_html( $foot ) ) . '</div>';
		}
		$out .= '</div></div></div>';
		return $out;
	}
}
