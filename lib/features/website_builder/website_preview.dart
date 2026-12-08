import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_windows/webview_windows.dart';

import '../../core/i18n/i18n.dart';
import '../legal_builder/legal_preview.dart' show LegalSelection;
import '../projects/widgets/react_project_card.dart' show Tw, twText;
import 'website_page_html.dart' show templateSectionClass;

/// The website builder's preview: the page in WebView2, as the web draws it in
/// an iframe, with the same in-page editing (builder-preview/editGestures.js,
/// editArtifacts.js, hoverHighlight.js, serializeEditedPage.js) and link
/// interceptor (page.jsx handleLinkClick), run by [_editorScript].

/// One draw of one page. [revision] is the web's iframeDoc.key and is also in
/// the document itself, so the page and the request can be matched.
@immutable
class WebsitePreviewRequest {
  const WebsitePreviewRequest({required this.html, required this.revision, this.pagename = '', this.editMode = false});

  final String html;
  final int revision;
  final String pagename;
  final bool editMode;

  @override
  bool operator ==(Object other) =>
      other is WebsitePreviewRequest && other.revision == revision && other.editMode == editMode && other.html == html;

  @override
  int get hashCode => Object.hash(revision, editMode);
}

/// What the builder can ask of the drawn page while editing.
abstract class WebsitePreviewEditor {
  /// serializeEditedPage: the body as it should be stored, read from a copy so
  /// the live page is never disturbed. Null when the page showing is not draw
  /// [revision], or can't be read.
  Future<String?> serialize(int revision);

  Future<void> dismiss();

  /// See LegalPreviewEditor.modify: the toolbar is the same one.
  Future<void> modify(String op, [Object? value]);

  /// handleImageUpload: changes the image or video [targetId] ([edit]), or
  /// puts a new one after it. [media] is `{ url, alt, width, height, align }`.
  Future<void> placeMedia(String targetId, Map<String, String> media, {required bool edit});
}

/// The link between the builder and whichever surface draws the page. Every
/// message names the draw it came from.
class WebsitePreviewBridge {
  /// Set by a surface that can edit; null otherwise.
  WebsitePreviewEditor? editor;

  /// The page finished loading, and takes edits if it was drawn to.
  ValueChanged<int>? onLoaded;

  /// The draw that has loaded, kept here so a new surface knows it isn't first.
  int? shown;

  /// A draw that had loaded is no longer what it was: the page went elsewhere
  /// or started over, and edits made in it are gone. It needs a new draw.
  ValueChanged<int>? onLost;

  /// The person changed something in the page.
  ValueChanged<int>? onDirty;
  ValueChanged<LegalSelection?>? onSelect;

  /// A link was clicked; nothing has been followed.
  ValueChanged<String>? onLink;
}

typedef WebsitePreviewSurfaceBuilder = Widget Function(
  BuildContext context,
  WebsitePreviewRequest request,
  WebsitePreviewBridge bridge,
);

/// What draws the page. Tests override it.
final websitePreviewSurfaceProvider = Provider<WebsitePreviewSurfaceBuilder>((ref) {
  if (Platform.isWindows) return (context, request, bridge) => WebsiteWebPreview(request: request, bridge: bridge);
  return (context, request, bridge) => _NoWebView(onShown: () => bridge.onLoaded?.call(request.revision));
});

/// What draws a page that isn't on the site yet, in the clone and build
/// dialogs. Tests override it.
final websiteSnippetSurfaceProvider = Provider<Widget Function(BuildContext context, String html)>(
  (ref) => (context, html) => Platform.isWindows
      ? WebsiteWebPreview(request: WebsitePreviewRequest(html: html, revision: html.hashCode))
      : const _NoWebView(),
);

const _editorScript = r'''
(() => {
  if (window !== window.top || window.__websiteEditor) return;
  const EDITING = 'data-weviy-editing';
  const HOVER = 'data-weviy-hover';
  const STYLE = 'data-weviy-hover-style';
  const LABEL = 'data-weviy-hover-label';
  const SELECTOR = '[data-editable], img, video';
  const TEXTLESS = ['hr', 'br', 'img', 'video', 'svg', 'input', 'iframe'];
  const OUTLINE = ['outline', 'outline-style', 'outline-color', 'outline-width', 'outline-offset'];
  const NAMES = { h1: 'Heading 1', h2: 'Heading 2', h3: 'Heading 3', h4: 'Heading 4', h5: 'Heading 5', h6: 'Heading 6',
    p: 'Text', span: 'Text', a: 'Link', button: 'Button', img: 'Image', video: 'Video', svg: 'Icon', i: 'Icon',
    section: 'Section', header: 'Header', footer: 'Footer', nav: 'Navigation', main: 'Main', aside: 'Sidebar',
    article: 'Article', form: 'Form', input: 'Input', textarea: 'Input', select: 'Dropdown', label: 'Label',
    ul: 'List', ol: 'List', li: 'List item', table: 'Table', div: 'Container' };
  const post = (m) => {
    try { window.chrome.webview.postMessage(Object.assign({ d: window.__woxeloDoc }, m)); } catch (e) {}
  };
  let on = false, active = null, hovered = null, label = null, counter = 0;

  const tag = (el) => (el && el.tagName ? el.tagName.toLowerCase() : '');
  const idOf = (el) => (el ? el.getAttribute('data-id') : null);
  const newId = (prefix) => {
    let id;
    do { id = prefix + '-' + Date.now() + '-' + counter++; } while (document.querySelector('[data-id="' + id + '"]'));
    return id;
  };
  const hoverTarget = (el) => {
    if (!el || el.nodeType !== 1 || !el.closest) return null;
    const icon = el.closest('svg, i');
    if (icon) return icon;
    const editable = el.closest(SELECTOR);
    if (editable) return editable;
    return tag(el) === 'html' || tag(el) === 'body' ? null : el;
  };
  const openTarget = (el) => {
    const t = hoverTarget(el);
    if (!t) return null;
    if (tag(t) !== 'svg' && tag(t) !== 'i') return t;
    const host = t.closest(SELECTOR) || t.parentElement;
    return host && tag(host) !== 'body' && tag(host) !== 'html' ? host : null;
  };
  const clearOutline = (el) => {
    OUTLINE.forEach((p) => el.style && el.style.removeProperty(p));
    if (el.getAttribute && el.getAttribute('style') === '') el.removeAttribute('style');
  };
  const release = (el) => {
    if (!el) return;
    el.removeAttribute('contenteditable');
    el.removeAttribute(EDITING);
    clearOutline(el);
    if (el.blur) el.blur();
  };
  const mediaOf = (el) => {
    const t = tag(el);
    if (t !== 'img' && t !== 'video') return null;
    const source = t === 'video' ? el.querySelector('source') : null;
    return {
      url: (source && source.src) || el.src || '',
      alt: el.alt || '',
      width: el.style.width || 'auto',
      height: el.style.height || 'auto',
      align: el.style.marginLeft === 'auto' && el.style.marginRight === 'auto' ? 'center'
        : el.style.marginLeft === 'auto' ? 'right' : 'left',
    };
  };
  const report = () => {
    if (!active || !active.isConnected) return;
    const r = active.getBoundingClientRect();
    const cs = window.getComputedStyle(active);
    post({
      t: 'select', id: idOf(active),
      rect: { x: r.left, y: r.top, w: r.width, h: r.height },
      size: parseInt(cs.fontSize, 10) || 16,
      font: active.style.fontFamily || cs.fontFamily || '',
      color: cs.color, background: cs.backgroundColor,
      media: mediaOf(active),
    });
  };
  const dirty = () => post({ t: 'dirty' });
  const activate = (el) => {
    if (!idOf(el)) el.setAttribute('data-id', newId('element'));
    if (active && active !== el) release(active);
    clearHover();
    if (!TEXTLESS.includes(tag(el))) el.setAttribute('contenteditable', 'true');
    el.setAttribute(EDITING, 'true');
    el.style.outline = '1px dashed #6610f2';
    el.style.outlineOffset = '4px';
    if (el.focus) el.focus();
    active = el;
    report();
  };
  const dismiss = () => {
    release(active);
    active = null;
    post({ t: 'select', id: null });
  };

  // ── hoverHighlight.js ──
  const placeLabel = () => {
    if (!label || !hovered) return;
    const r = hovered.getBoundingClientRect();
    if (r.bottom < 0 || r.top > innerHeight) { label.style.visibility = 'hidden'; return; }
    label.style.visibility = 'visible';
    const above = r.top - label.offsetHeight - 4;
    label.style.top = Math.min(above >= 4 ? above : 4, Math.max(4, innerHeight - label.offsetHeight - 4)) + 'px';
    label.style.left = Math.max(4, Math.min(r.left, Math.max(4, innerWidth - label.offsetWidth - 4))) + 'px';
  };
  const clearHover = () => {
    if (hovered) hovered.removeAttribute(HOVER);
    hovered = null;
    if (label) label.remove();
    label = null;
  };
  const onOver = (e) => {
    if (!on) return;
    const t = hoverTarget(e.target);
    if (t === hovered) return;
    clearHover();
    if (!t || t === active) return;
    t.setAttribute(HOVER, 'true');
    hovered = t;
    label = document.createElement('div');
    label.setAttribute(LABEL, 'true');
    label.textContent = NAMES[tag(t)] || tag(t).charAt(0).toUpperCase() + tag(t).slice(1);
    document.body.appendChild(label);
    placeLabel();
  };

  // ── serializeEditedPage.js, on a copy ──
  const strip = (root) => {
    root.querySelectorAll('[' + HOVER + ']').forEach((el) => el.removeAttribute(HOVER));
    root.querySelectorAll('[' + LABEL + '], style[' + STYLE + ']').forEach((el) => el.remove());
    root.querySelectorAll('[' + EDITING + ']').forEach((el) => { el.removeAttribute(EDITING); clearOutline(el); });
    root.querySelectorAll('[contenteditable]').forEach((el) => el.removeAttribute('contenteditable'));
    root.querySelectorAll('[style*="outline"]').forEach((el) => {
      const c = (el.style.outlineColor || '').toLowerCase();
      if (el.style.outlineStyle === 'dashed' && (c === '#6610f2' || c === 'rgb(102, 16, 242)')) clearOutline(el);
    });
    root.querySelectorAll('[data-woxelo-class]').forEach((el) => {
      if (el.getAttribute('class') === '__SECTION_CLASS__') el.removeAttribute('class');
      el.removeAttribute('data-woxelo-class');
    });
    root.querySelectorAll('style[data-source], script[data-source], base[data-source], div[data-source="shell"], style[data-edit-mode]')
      .forEach((el) => el.remove());
  };

  // ── renderTemplateIframeHTML.js addEditableAttributes ──
  const markEditable = () => {
    // An id twice (the web numbers from 1 on every load) would have one
    // element edited in another's place.
    const seen = new Set();
    document.body.querySelectorAll('[data-id]').forEach((el) => {
      const id = idOf(el);
      if (seen.has(id) && el.hasAttribute('data-editable')) el.setAttribute('data-id', newId('element'));
      else seen.add(id);
    });
    let n = 1;
    const next = () => { while (seen.has('element-' + n)) n++; return 'element-' + n++; };
    ['h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'p', 'span', 'a', 'button',
      '.heading', '.title', '.subtitle', '.text', '.description', '.label'].forEach((sel) =>
      document.body.querySelectorAll(sel).forEach((el) => {
        if (el.hasAttribute('data-editable') || el.closest('[data-source]')) return;
        el.setAttribute('data-editable', 'true');
        if (!idOf(el)) el.setAttribute('data-id', next());
      }));
    document.body.querySelectorAll('img, video').forEach((el) => {
      if (el.hasAttribute('data-editable')) return;
      el.setAttribute('data-editable', 'true');
      if (!idOf(el)) el.setAttribute('data-id', newId('media'));
    });
  };

  const onOpen = (e) => {
    if (!on) return;
    const t = openTarget(e.target);
    if (!t) return;
    e.preventDefault();
    e.stopPropagation();
    activate(t);
    if (!TEXTLESS.includes(tag(t)) && document.caretRangeFromPoint) {
      const range = document.caretRangeFromPoint(e.clientX, e.clientY);
      const sel = document.getSelection();
      if (range && sel) { sel.removeAllRanges(); sel.addRange(range); }
    }
  };
  const onDown = (e) => {
    if (!on || !active) return;
    if (e.target && e.target.nodeType === 1 && active.contains(e.target)) return;
    dismiss();
  };
  document.addEventListener('dblclick', onOpen, true);
  document.addEventListener('contextmenu', onOpen, true);
  document.addEventListener('mousedown', onDown, true);
  document.addEventListener('keydown', (e) => { if (on && active && e.key === 'Escape') dismiss(); }, true);
  // Only a person's typing counts: a page script firing `input` is not an edit.
  document.addEventListener('input', (e) => {
    if (!on || !e.isTrusted || !active || !active.contains(e.target)) return;
    dirty();
    report();
  }, true);
  document.addEventListener('mouseover', onOver, true);
  document.addEventListener('mouseleave', clearHover, true);
  window.addEventListener('blur', clearHover);
  const reflow = () => { placeLabel(); report(); };
  window.addEventListener('scroll', reflow, true);
  window.addEventListener('resize', reflow);

  // ── page.jsx handleLinkClick ── the preview itself never navigates.
  document.addEventListener('click', (e) => {
    const link = e.target && e.target.closest ? e.target.closest('a') : null;
    if (!link) return;
    const href = (link.getAttribute('href') || '').trim();
    if (!href) return;
    if (/^(javascript:|mailto:|tel:)/i.test(href) && !on) return;
    e.preventDefault();
    if (on || href === '#') return;
    if (href.startsWith('#')) {
      let target = null;
      try { target = document.getElementById(decodeURIComponent(href.slice(1))); } catch (err) {}
      if (target) target.scrollIntoView({ behavior: 'smooth' });
      return;
    }
    e.stopPropagation();
    post({ t: 'link', href });
  }, true);
  window.addEventListener('submit', (e) => { if (!e.defaultPrevented) e.preventDefault(); });

  // ── InsertElementMenu.jsx INSERTABLE_ELEMENTS ──
  const make = (name, { text, styles, attrs, editable = true } = {}) => {
    const node = document.createElement(name);
    if (text) node.textContent = text;
    Object.assign(node.style, styles || {});
    Object.entries(attrs || {}).forEach(([k, v]) => node.setAttribute(k, v));
    node.setAttribute('data-id', newId('inserted'));
    if (editable) node.setAttribute('data-editable', 'true');
    return node;
  };
  const insertable = {
    heading: () => make('h2', { text: 'New heading', styles: { margin: '16px 0', fontWeight: '700' } }),
    text: () => make('p', { text: 'New paragraph. Double-click to edit this text.', styles: { margin: '12px 0', lineHeight: '1.6' } }),
    button: () => make('a', { text: 'Click me', attrs: { href: '#' }, styles: {
      display: 'inline-block', margin: '12px 0', padding: '12px 24px', borderRadius: '8px',
      background: '#111827', color: '#ffffff', textDecoration: 'none', fontWeight: '600' } }),
    link: () => make('a', { text: 'New link', attrs: { href: '#' }, styles: { textDecoration: 'underline' } }),
    list: () => {
      const list = make('ul', { styles: { margin: '12px 0', paddingLeft: '20px', lineHeight: '1.8' } });
      ['First item', 'Second item', 'Third item'].forEach((text) => list.appendChild(make('li', { text })));
      return list;
    },
    divider: () => make('hr', { editable: false, styles: {
      margin: '24px 0', border: 'none', borderTop: '1px solid currentColor', opacity: '0.2' } }),
    spacer: () => make('div', { editable: false, attrs: { 'aria-hidden': 'true' }, styles: { height: '48px' } }),
  };

  const placeMedia = (targetId, m, edit) => {
    const el = on ? document.querySelector('[data-id="' + targetId + '"]') : null;
    if (!el) return false;
    const sized = (v) => (v && v !== 'auto' ? v : '');
    if (edit) {
      if (tag(el) === 'img') {
        el.src = m.url;
        el.removeAttribute('srcset');
        el.alt = m.alt || 'Image';
      } else if (tag(el) === 'video') {
        const source = el.querySelector('source');
        if (source) source.src = m.url; else el.src = m.url;
      }
      el.style.width = sized(m.width);
      el.style.maxWidth = '100%';
      el.style.height = sized(m.height);
      el.style.marginLeft = m.align === 'center' || m.align === 'right' ? 'auto' : '0';
      el.style.marginRight = m.align === 'center' || m.align !== 'right' ? 'auto' : '0';
    } else {
      const video = (m.url || '').endsWith('.mp4') || m.type === 'video';
      const node = document.createElement(video ? 'video' : 'img');
      node.src = m.url;
      if (video) { node.controls = true; node.playsInline = true; } else node.alt = m.alt || 'Inserted image';
      Object.assign(node.style, { maxWidth: '100%', display: 'block', borderRadius: '12px', margin: '16px auto' });
      if (sized(m.width)) node.style.width = m.width;
      if (sized(m.height)) node.style.height = m.height;
      node.setAttribute('data-editable', 'true');
      node.setAttribute('data-id', newId(video ? 'video' : 'img'));
      el.insertAdjacentElement('afterend', node);
    }
    dirty();
    return true;
  };

  const modify = (op, value) => {
    const el = active;
    if (!on || !el || !el.isConnected) return false;
    switch (op) {
      case 'bold': {
        const w = el.style.fontWeight;
        el.style.fontWeight = w === 'bold' || parseInt(w) >= 600 ? 'normal' : 'bold';
        break;
      }
      case 'italic': el.style.fontStyle = el.style.fontStyle === 'italic' ? 'normal' : 'italic'; break;
      case 'underline': el.style.textDecoration = el.style.textDecoration.includes('underline') ? 'none' : 'underline'; break;
      case 'left': case 'center': case 'right': el.style.textAlign = op; break;
      case 'size': el.style.fontSize = value + 'px'; break;
      case 'font': el.style.fontFamily = value; break;
      case 'color': el.style.color = value; break;
      case 'background':
        el.style.backgroundColor = value;
        el.style.padding = '2px 4px';
        el.style.borderRadius = '4px';
        break;
      case 'link': {
        const link = document.createElement('a');
        link.href = value;
        link.target = '_blank';
        link.rel = 'noopener noreferrer';
        link.innerHTML = el.innerHTML;
        link.style.cssText = el.style.cssText;
        link.setAttribute('data-editable', 'true');
        link.setAttribute('data-id', idOf(el));
        el.replaceWith(link);
        activate(link);
        break;
      }
      case 'insert': {
        const build = insertable[value];
        if (!build) return false;
        const node = build();
        el.insertAdjacentElement('afterend', node);
        if (node.scrollIntoView) node.scrollIntoView({ block: 'nearest' });
        activate(node);
        break;
      }
      case 'duplicate': {
        const clone = el.cloneNode(true);
        release(clone);
        clone.setAttribute('data-id', newId('el'));
        clone.querySelectorAll('[data-id]').forEach((c) => c.setAttribute('data-id', newId('el')));
        el.insertAdjacentElement('afterend', clone);
        break;
      }
      case 'delete': clearHover(); el.remove(); active = null; post({ t: 'select', id: null }); break;
      default: return false;
    }
    dirty();
    report();
    return true;
  };

  window.__websiteEditor = {
    placeMedia, dismiss, modify,
    // True only when this call turned it on.
    enable() {
      if (on || !document.body) return false;
      on = true;
      markEditable();
      const style = document.createElement('style');
      style.setAttribute(STYLE, 'true');
      style.innerHTML = '[data-editable="true"], img, video { cursor: pointer; }'
        + '[' + HOVER + '="true"] { outline: 2px solid #6610f2 !important; outline-offset: 2px !important; }'
        + '[' + LABEL + '] { position: fixed; z-index: 2147483647; pointer-events: none; padding: 2px 7px;'
        + ' border-radius: 4px; background: #6610f2; color: #fff; -webkit-text-fill-color: #fff !important;'
        + ' font: 600 11px/1.5 ui-sans-serif, system-ui, "Segoe UI", sans-serif; letter-spacing: 0.02em;'
        + ' white-space: nowrap; box-shadow: 0 1px 3px rgba(0, 0, 0, 0.25); }';
      (document.head || document.documentElement).appendChild(style);
      return true;
    },
    serialize(revision) {
      if (!on || window.__woxeloDoc !== revision || !document.body) return null;
      const copy = document.body.cloneNode(true);
      strip(copy);
      return copy.innerHTML.trim();
    },
  };
})();
''';

/// The page in WebView2. Without a [bridge] it is only a picture: the dialogs'
/// previews of pages from elsewhere.
class WebsiteWebPreview extends StatefulWidget {
  const WebsiteWebPreview({super.key, required this.request, this.bridge});

  final WebsitePreviewRequest request;
  final WebsitePreviewBridge? bridge;

  @override
  State<WebsiteWebPreview> createState() => _WebsiteWebPreviewState();
}

class _WebsiteWebPreviewState extends State<WebsiteWebPreview> implements WebsitePreviewEditor {
  final _controller = WebviewController();
  final _subs = <StreamSubscription<Object?>>[];
  bool _ready = false;
  bool _problem = false;

  Directory? _dir;

  static int _instances = 0;
  final _host = 'preview-${_instances++}.woxelo.invalid';

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  Future<void> _init() async {
    try {
      if (await WebviewController.getWebViewVersion() == null) {
        if (mounted) setState(() => _problem = true);
        return;
      }
      await _controller.initialize();
      await _controller.setPopupWindowPolicy(WebviewPopupWindowPolicy.deny);
      await _controller.setBackgroundColor(Colors.white);
      if (widget.bridge != null) {
        await _controller
            .addScriptToExecuteOnDocumentCreated(_editorScript.replaceFirst('__SECTION_CLASS__', templateSectionClass));
        _subs
          ..add(_controller.loadingState.listen((s) {
            if (s == LoadingState.navigationCompleted) unawaited(_onCompleted());
          }))
          ..add(_controller.webMessage.listen(_onMessage));
      }
      if (!mounted) return;
      setState(() => _ready = true);
      widget.bridge?.editor = this;
      await _load();
    } catch (e) {
      debugPrint('[website-preview] $e');
      if (mounted) setState(() => _problem = true);
    }
  }

  /// WebView2 takes at most 2 MB as a string, and a cloned page is often more:
  /// those go through a file on a made-up host of this preview's own.
  Future<void> _load() async {
    final request = widget.request;
    try {
      if (request.html.length < 900000) return await _controller.loadStringContent(request.html);
      var dir = _dir;
      if (dir == null) {
        dir = _dir = await Directory.systemTemp.createTemp('woxelo_preview');
        await _controller.addVirtualHostNameMapping(_host, dir.path, WebviewHostResourceAccessKind.deny);
      }
      // The mark makes it UTF-8 whatever the page says of itself.
      await File('${dir.path}${Platform.pathSeparator}page.html')
          .writeAsBytes([0xEF, 0xBB, 0xBF, ...utf8.encode(request.html)], flush: true);
      if (mounted && request == widget.request) await _controller.loadUrl('https://$_host/page.html?r=${request.revision}');
    } catch (e) {
      debugPrint('[website-preview] $e');
    }
  }

  Future<void> _onCompleted() async {
    try {
      final shown = await _controller.executeScript('window.__woxeloDoc ?? null');
      if (!mounted) return;
      final request = widget.request;
      final bridge = widget.bridge;
      if (bridge == null) return;
      if (shown is! num) {
        // A script took the preview somewhere else.
        if (bridge.shown == request.revision) bridge.onLost?.call(request.revision);
        return;
      }
      if (shown.toInt() != request.revision) return;
      final fresh = request.editMode &&
          await _controller.executeScript('window.__websiteEditor ? window.__websiteEditor.enable() : false') == true;
      if (!mounted || request != widget.request) return;
      if (bridge.shown == request.revision) {
        // The same draw from its first markup again: a script reloaded it, or
        // this is a new surface for it. What was edited in it is gone.
        if (fresh) bridge.onLost?.call(request.revision);
        return;
      }
      bridge.shown = request.revision;
      bridge.onLoaded?.call(request.revision);
    } catch (_) {
      // The page went away under the call.
    }
  }

  void _onMessage(Object? message) {
    final bridge = widget.bridge;
    if (message is! Map || bridge == null || message['d'] != widget.request.revision) return;
    switch (message['t']) {
      case 'dirty':
        bridge.onDirty?.call(widget.request.revision);
      case 'select':
        bridge.onSelect?.call(LegalSelection.fromMessage(message));
      case 'link':
        if (message['href'] is String) bridge.onLink?.call(message['href'] as String);
    }
  }

  @override
  void didUpdateWidget(WebsiteWebPreview old) {
    super.didUpdateWidget(old);
    if (!_ready) return;
    widget.bridge?.editor = this;
    if (old.request != widget.request) unawaited(_load());
  }

  @override
  void dispose() {
    if (identical(widget.bridge?.editor, this)) widget.bridge?.editor = null;
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    unawaited(_controller.dispose());
    final dir = _dir;
    if (dir != null) unawaited(dir.delete(recursive: true).then<void>((_) {}, onError: (_) {}));
    super.dispose();
  }

  @override
  Future<String?> serialize(int revision) async {
    final result = await _controller
        .executeScript('window.__websiteEditor ? window.__websiteEditor.serialize($revision) : null');
    return result is String ? result : null;
  }

  @override
  Future<void> dismiss() async {
    await _controller.executeScript('window.__websiteEditor && window.__websiteEditor.dismiss()');
  }

  @override
  Future<void> modify(String op, [Object? value]) async {
    await _controller
        .executeScript('window.__websiteEditor && window.__websiteEditor.modify(${jsonEncode(op)}, ${jsonEncode(value)})');
  }

  @override
  Future<void> placeMedia(String targetId, Map<String, String> media, {required bool edit}) async {
    await _controller.executeScript(
      'window.__websiteEditor && window.__websiteEditor.placeMedia(${jsonEncode(targetId)}, ${jsonEncode(media)}, $edit)',
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_problem) return _NoWebView(onShown: () => widget.bridge?.onLoaded?.call(widget.request.revision));
    if (!_ready) return const ColoredBox(color: Tw.white);
    return Webview(_controller);
  }
}

/// Where there is no WebView2: a website can't be drawn any other way.
class _NoWebView extends StatefulWidget {
  const _NoWebView({this.onShown});

  final VoidCallback? onShown;

  @override
  State<_NoWebView> createState() => _NoWebViewState();
}

class _NoWebViewState extends State<_NoWebView> {
  @override
  void initState() {
    super.initState();
    // Lifts the "Loading page" cover.
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onShown?.call());
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: Tw.white,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'The preview needs the Microsoft Edge WebView2 Runtime, which isn’t installed on this computer.'.tr,
              textAlign: TextAlign.center,
              style: twText(14, color: Tw.gray600),
            ),
          ),
        ),
      );
}
