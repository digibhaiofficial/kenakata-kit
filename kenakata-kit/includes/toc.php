<?php
/**
 * Table of contents for long product descriptions and blog posts.
 *
 * Built from the headings already in the text (H2, optionally H3): each heading gets an id and a short linked
 * list is placed before the first heading. Plain HTML (details/summary), no script. When on, the plugin is
 * registered with Rank Math as a table-of-contents plugin, so its "Use a table of contents" test passes.
 *
 * @package KenakataKit
 */

defined( 'ABSPATH' ) || exit;

/** Post types the list is added to, from the "Where" setting. */
function kk_toc_post_types() {
	$where = (string) kk_opt( 'seo_toc_where' );
	if ( 'post' === $where ) {
		return array( 'post' );
	}
	if ( 'both' === $where ) {
		return array( 'product', 'post' );
	}
	return array( 'product' );
}

/**
 * Adds ids to the headings of $content and returns [ content, items ]; items are [ level, id, text ].
 * Headings that already have an id keep it.
 */
function kk_toc_collect( $content ) {
	$levels = 'h2h3' === kk_opt( 'seo_toc_levels' ) ? '23' : '2';
	$items  = array();
	$used   = array();
	$out    = preg_replace_callback(
		'#<h([' . $levels . '])(\s[^>]*)?>(.*?)</h\1>#is',
		function ( $m ) use ( &$items, &$used ) {
			$attrs = isset( $m[2] ) ? $m[2] : '';
			$text  = trim( preg_replace( '/\s+/u', ' ', html_entity_decode( wp_strip_all_tags( $m[3] ), ENT_QUOTES, 'UTF-8' ) ) );
			if ( '' === $text ) {
				return $m[0];
			}
			if ( preg_match( '/\sid\s*=\s*(["\'])(.*?)\1/i', $attrs, $idm ) && '' !== $idm[2] ) {
				$id = $idm[2];
			} else {
				$base = sanitize_title( $text );
				if ( '' === $base || is_numeric( $base ) ) {
					$base = 'section';
				}
				$id = $base;
				$n  = 2;
				while ( isset( $used[ $id ] ) ) {
					$id = $base . '-' . $n++;
				}
				$attrs .= ' id="' . esc_attr( $id ) . '"';
			}
			$used[ $id ] = true;
			$items[]     = array( (int) $m[1], $id, $text );
			return '<h' . $m[1] . $attrs . '>' . $m[3] . '</h' . $m[1] . '>';
		},
		$content
	);
	return array( null === $out ? $content : $out, $items );
}

/** The list itself. */
function kk_toc_html( $items ) {
	$title = trim( (string) kk_opt( 'seo_toc_title' ) );
	$html  = '<nav class="kk-toc" aria-label="' . esc_attr( '' !== $title ? $title : __( 'Contents', 'kenakata-kit' ) ) . '"><details' . ( kk_opt( 'seo_toc_open' ) ? ' open' : '' ) . '>';
	$html .= '<summary class="kk-toc__title">' . esc_html( '' !== $title ? $title : __( 'Contents', 'kenakata-kit' ) ) . '</summary><ol class="kk-toc__list">';
	$open_sub = false;
	foreach ( $items as $i => $it ) {
		list( $level, $id, $text ) = $it;
		if ( 3 === $level && $i > 0 ) {
			if ( ! $open_sub ) {
				$html     = preg_replace( '#</li>$#', '', $html ) . '<ol class="kk-toc__sub">';
				$open_sub = true;
			}
		} elseif ( $open_sub ) {
			$html    .= '</ol></li>';
			$open_sub = false;
		}
		$html .= '<li><a href="#' . esc_attr( $id ) . '">' . esc_html( $text ) . '</a></li>';
	}
	if ( $open_sub ) {
		$html .= '</ol></li>';
	}
	return $html . '</ol></details></nav>';
}

/** $content with the list before its first heading ('' changes nothing when there are too few headings). */
function kk_toc_apply( $content ) {
	if ( false !== strpos( $content, 'kk-toc' ) ) {
		return $content;
	}
	list( $with_ids, $items ) = kk_toc_collect( $content );
	if ( count( $items ) < max( 2, (int) kk_opt( 'seo_toc_min' ) ) ) {
		return $content;
	}
	$pos = strpos( $with_ids, '<h' . $items[0][0] );
	// Put the list after the first heading when the text starts with it (a heading that only repeats the
	// product name), so the reader first sees what the product is.
	if ( false !== $pos && '' === trim( wp_strip_all_tags( substr( $with_ids, 0, $pos ) ) ) && count( $items ) > 1 ) {
		$second = strpos( $with_ids, '<h' . $items[1][0], $pos + 3 );
		if ( false !== $second ) {
			$pos = $second;
			array_shift( $items ); // that heading is above the list: no link back up to it
		}
	}
	if ( false === $pos ) {
		return $content;
	}
	return substr( $with_ids, 0, $pos ) . kk_toc_html( $items ) . substr( $with_ids, $pos );
}

if ( kk_opt( 'seo_toc_enable' ) ) {
	add_filter( 'the_content', function ( $content ) {
		if ( is_admin() || wp_doing_ajax() || is_feed() || ! is_singular( kk_toc_post_types() ) || doing_action( 'wp_head' ) || doing_filter( 'get_the_excerpt' ) || doing_filter( 'wp_trim_excerpt' ) || (int) get_the_ID() !== (int) get_queried_object_id() ) {
			return $content;
		}
		return kk_toc_apply( $content );
	}, 12 );

	// Rank Math finds a table of contents only through the plugins it knows; tell it this one makes one.
	add_filter( 'rank_math/researches/toc_plugins', function ( $plugins ) {
		$plugins = is_array( $plugins ) ? $plugins : array();
		$plugins[ plugin_basename( KK_FILE ) ] = 'Kenakata Kit';
		return $plugins;
	} );
}
