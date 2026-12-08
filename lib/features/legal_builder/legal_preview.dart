import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_windows/webview_windows.dart';

import '../chat/ai_message_text.dart';
import '../legal/legal_document_screen.dart' show legalDocumentMarkdown;
import '../projects/widgets/react_project_card.dart' show Tw, twText;

/// The legal builder's preview.
///
/// The web writes renderLegalPageHTML's document into an iframe
/// (`doc.write`), so the page's own CSS, Bootstrap and customJs all apply,
/// and edit mode works on that live DOM (builder-preview/editGestures.js,
/// editArtifacts.js, hoverHighlight.js; the save serializes it with
/// saveLegalPage.js serializeLegalPageBody). To stay faithful the desktop
/// does the same in WebView2: the document is loaded as a string and a small
/// script ([_editorScript]) gives it the same double-click editing, outline,
/// Escape / click-away release and serialization.
///
/// Where WebView2 is missing (or off Windows) the document is drawn natively
/// as Markdown (legalDocumentMarkdown), read-only.

/// One draw of the document. [revision] is the web's iframeKey: a bump loads
/// the same HTML again.
@immutable
class LegalPreviewRequest {
  const LegalPreviewRequest({required this.html, this.editMode = false, this.revision = 0});

  final String html;
  final bool editMode;
  final int revision;

  @override
  bool operator ==(Object other) =>
      other is LegalPreviewRequest && other.html == html && other.editMode == editMode && other.revision == revision;

  @override
  int get hashCode => Object.hash(html, editMode, revision);
}

/// What the screen can ask of the drawn page while editing.
abstract class LegalPreviewEditor {
  /// stripEditArtifacts + serializeLegalPageBody: the body as it should be
  /// stored. Null when the page can't be read.
  Future<String?> serialize(String customJs);

  /// dismissSelection: outline and contenteditable off.
  Future<void> dismiss();

  /// One of the toolbar's operations on the selected element: 'bold',
  /// 'italic', 'underline', 'left', 'center', 'right', 'duplicate', 'delete',
  /// or with a [value]: 'size' (px), 'font' (a CSS family), 'color',
  /// 'background' (hex), 'link' (a URL), 'insert' (an element id from
  /// InsertElementMenu: 'heading', 'text', …).
  Future<void> modify(String op, [Object? value]);

  /// handleImageUpload: changes the image or video [targetId] ([edit]), or
  /// inserts a new one after it. [media] is `{ url, alt, width, height, align }`.
  Future<void> placeMedia(String targetId, Map<String, String> media, {required bool edit});
}

/// The element being edited, as the toolbar shows it: its position in the
/// preview and its live styles (RichTextEditor's onReadElement).
@immutable
class LegalSelection {
  const LegalSelection({
    required this.id,
    this.rect = Rect.zero,
    this.fontSize = 16,
    this.fontFamily = '',
    this.color = '',
    this.background = '',
    this.media,
  });

  final String id;
  final Rect rect;
  final int fontSize;
  final String fontFamily;

  /// CSS colours as computed: `rgb(…)`.
  final String color;
  final String background;

  /// For an image or video: `{ url, alt, width, height, align }`.
  final Map<String, String>? media;

  static LegalSelection? fromMessage(Map message) {
    final id = message['id'];
    if (id == null) return null;
    double n(Object? v) => v is num ? v.toDouble() : 0;
    final r = message['rect'] is Map ? message['rect'] as Map : const {};
    final media = message['media'];
    return LegalSelection(
      id: '$id',
      rect: Rect.fromLTWH(n(r['x']), n(r['y']), n(r['w']), n(r['h'])),
      fontSize: message['size'] is num ? (message['size'] as num).toInt() : 16,
      fontFamily: '${message['font'] ?? ''}',
      color: '${message['color'] ?? ''}',
      background: '${message['background'] ?? ''}',
      media: media is Map ? {for (final e in media.entries) '${e.key}': '${e.value ?? ''}'} : null,
    );
  }
}

/// The link between the screen and whichever surface draws the page.
class LegalPreviewBridge {
  /// Set by a surface that can edit; null otherwise.
  LegalPreviewEditor? editor;

  /// The text changed (the web's onDirty).
  VoidCallback? onDirty;

  /// An element was opened for editing, moved or restyled; or let go (null).
  ValueChanged<LegalSelection?>? onSelect;
}

typedef LegalPreviewSurfaceBuilder = Widget Function(BuildContext context, LegalPreviewRequest request, LegalPreviewBridge bridge);

/// What draws the document. Tests override it.
final legalPreviewSurfaceProvider = Provider<LegalPreviewSurfaceBuilder>((ref) {
  if (Platform.isWindows) return (context, request, bridge) => LegalWebPreview(request: request, bridge: bridge);
  return (context, request, bridge) => LegalNativePreview(html: request.html);
});

/// The document read natively, for when there is no WebView2.
class LegalNativePreview extends StatelessWidget {
  const LegalNativePreview({super.key, required this.html});

  final String html;

  @override
  Widget build(BuildContext context) {
    // White like the web's iframe, whatever the theme: the document has its own look.
    return Theme(
      data: ThemeData.light(),
      child: ColoredBox(
        color: Tw.white,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(32, 40, 32, 64),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: AiMessageText(
                text: legalDocumentMarkdown(html),
                style: twText(15, color: const Color(0xFF131920), lineHeight: 24),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// editGestures.js + editArtifacts.js + hoverHighlight.js +
/// renderLegalPageHTML's addEditableAttributesToLegalPage +
/// saveLegalPage.js serializeLegalPageBody, run inside the page.
const _editorScript = r'''
(() => {
  if (window.__legalEditor) return;
  const EDITING = 'data-weviy-editing';
  const HOVER = 'data-weviy-hover';
  const STYLE = 'data-weviy-hover-style';
  const SELECTOR = '[data-editable], img, video';
  const TEXTLESS = ['hr', 'br', 'img', 'video', 'svg', 'input', 'iframe'];
  const OUTLINE = ['outline', 'outline-style', 'outline-color', 'outline-width', 'outline-offset'];
  const post = (m) => { try { window.chrome.webview.postMessage(m); } catch (e) {} };
  let on = false, activeId = null, hovered = null, counter = 0;

  const tag = (el) => (el && el.tagName ? el.tagName.toLowerCase() : '');
  const byId = (id) => (id ? document.querySelector('[data-id="' + id + '"]') : null);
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
    const host = (t.parentElement && t.parentElement.closest(SELECTOR)) || t.parentElement;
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
  // Where the selection is and how it looks, for the toolbar.
  const report = () => {
    const el = byId(activeId);
    if (!el) return;
    const r = el.getBoundingClientRect();
    const cs = window.getComputedStyle(el);
    post({
      t: 'select', id: activeId,
      rect: { x: r.left, y: r.top, w: r.width, h: r.height },
      size: parseInt(cs.fontSize, 10) || 16,
      font: el.style.fontFamily || cs.fontFamily || '',
      color: cs.color, background: cs.backgroundColor,
      media: mediaOf(el),
    });
  };
  const activate = (el) => {
    let id = el.getAttribute('data-id');
    if (!id) { id = 'el-' + Date.now() + '-' + counter++; el.setAttribute('data-id', id); }
    if (activeId && activeId !== id) release(byId(activeId));
    el.removeAttribute(HOVER);
    if (!TEXTLESS.includes(tag(el))) el.setAttribute('contenteditable', 'true');
    el.setAttribute(EDITING, 'true');
    el.style.outline = '1px dashed #6610f2';
    el.style.outlineOffset = '4px';
    if (el.focus) el.focus();
    activeId = id;
    report();
  };
  const dismiss = () => {
    if (activeId) release(byId(activeId));
    activeId = null;
    post({ t: 'select', id: null });
  };
  const clearHover = () => {
    if (hovered) hovered.removeAttribute(HOVER);
    hovered = null;
  };
  const strip = () => {
    clearHover();
    document.querySelectorAll('[' + HOVER + ']').forEach((el) => el.removeAttribute(HOVER));
    const s = document.querySelector('style[' + STYLE + ']');
    if (s) s.remove();
    document.querySelectorAll('[' + EDITING + ']').forEach(release);
    document.querySelectorAll('[contenteditable]').forEach((el) => el.removeAttribute('contenteditable'));
    document.querySelectorAll('[style*="outline"]').forEach((el) => {
      const c = (el.style.outlineColor || '').toLowerCase();
      if (el.style.outlineStyle === 'dashed' && (c === '#6610f2' || c === 'rgb(102, 16, 242)')) clearOutline(el);
    });
  };
  const markEditable = () => {
    const selectors = ['h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'p', 'li', 'span', 'strong',
      '.termsHero-title h2', '.terms-content p', '.terms-content h1', '.terms-content h2',
      '.terms-content h3', '.terms-content li'];
    let n = 1;
    selectors.forEach((sel) => document.body.querySelectorAll(sel).forEach((el) => {
      if (el.closest('script') || el.hasAttribute('data-editable')) return;
      if (el.textContent.trim().length > 5) {
        el.setAttribute('data-editable', 'true');
        el.setAttribute('data-id', 'legal-el-' + n++);
      }
    }));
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
    if (!on || !document.querySelector('[' + EDITING + ']')) return;
    if (e.target && e.target.nodeType === 1 && e.target.closest('[' + EDITING + ']')) return;
    dismiss();
  };
  const onKey = (e) => { if (on && e.key === 'Escape') dismiss(); };
  const onInput = () => { if (on) { post({ t: 'dirty' }); report(); } };
  const onOver = (e) => {
    if (!on) return;
    const t = hoverTarget(e.target);
    if (t === hovered) return;
    clearHover();
    if (!t || (activeId && t.getAttribute('data-id') === activeId)) return;
    t.setAttribute(HOVER, 'true');
    hovered = t;
  };
  document.addEventListener('dblclick', onOpen, true);
  document.addEventListener('contextmenu', onOpen, true);
  document.addEventListener('mousedown', onDown, true);
  document.addEventListener('keydown', onKey, true);
  document.addEventListener('input', onInput, true);
  document.addEventListener('mouseover', onOver, true);
  document.addEventListener('mouseleave', clearHover, true);
  window.addEventListener('scroll', report, true);
  window.addEventListener('resize', report);

  // InsertElementMenu.jsx INSERTABLE_ELEMENTS.
  const make = (name, { text, styles, attrs, editable = true } = {}) => {
    const node = document.createElement(name);
    if (text) node.textContent = text;
    Object.assign(node.style, styles || {});
    Object.entries(attrs || {}).forEach(([k, v]) => node.setAttribute(k, v));
    node.setAttribute('data-id', 'inserted-' + Date.now() + '-' + counter++);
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
    const el = byId(targetId);
    if (!el) return false;
    const sized = (v) => (v && v !== 'auto' ? v : '');
    if (edit) {
      if (tag(el) === 'img') {
        el.src = m.url;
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
      node.setAttribute('data-id', (video ? 'video-' : 'img-') + Date.now());
      el.insertAdjacentElement('afterend', node);
    }
    post({ t: 'dirty' });
    return true;
  };

  const modify = (op, value) => {
    const el = byId(activeId);
    if (!el) return false;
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
        link.setAttribute('data-id', activeId);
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
        clone.setAttribute('data-id', 'el-' + Date.now());
        release(clone);
        el.insertAdjacentElement('afterend', clone);
        break;
      }
      case 'delete': el.remove(); activeId = null; post({ t: 'select', id: null }); break;
      default: return false;
    }
    post({ t: 'dirty' });
    report();
    return true;
  };

  window.__legalEditor = {
    placeMedia,
    enable() {
      if (on) return true;
      on = true;
      markEditable();
      if (!document.querySelector('style[' + STYLE + ']')) {
        const style = document.createElement('style');
        style.setAttribute(STYLE, 'true');
        style.innerHTML = '[' + HOVER + '="true"] { outline: 2px solid #6610f2 !important; outline-offset: 2px !important; }';
        (document.head || document.documentElement).appendChild(style);
      }
      return true;
    },
    dismiss,
    modify,
    serialize(customJs) {
      strip();
      activeId = null;
      const clone = document.body.cloneNode(true);
      const stored = (customJs || '').trim();
      clone.querySelectorAll('script').forEach((el) => {
        const src = el.getAttribute('src') || '';
        const text = (el.textContent || '').trim();
        if (src.includes('cdn.jsdelivr.net/npm/bootstrap') || text.includes("e.message.includes('CORS')") ||
            (stored && text === stored)) el.remove();
      });
      return clone.innerHTML.trim();
    },
  };
})();
''';

/// The document in WebView2.
class LegalWebPreview extends StatefulWidget {
  const LegalWebPreview({super.key, required this.request, required this.bridge});

  final LegalPreviewRequest request;
  final LegalPreviewBridge bridge;

  @override
  State<LegalWebPreview> createState() => _LegalWebPreviewState();
}

class _LegalWebPreviewState extends State<LegalWebPreview> implements LegalPreviewEditor {
  final _controller = WebviewController();
  final _subs = <StreamSubscription<Object?>>[];
  bool _ready = false;
  bool _problem = false;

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
      await _controller.addScriptToExecuteOnDocumentCreated(_editorScript);
      _subs
        ..add(_controller.loadingState.listen((s) {
          if (s == LoadingState.navigationCompleted && widget.request.editMode) unawaited(_enableEditing());
        }))
        ..add(_controller.webMessage.listen(_onMessage));
      if (!mounted) return;
      setState(() => _ready = true);
      widget.bridge.editor = this;
      await _controller.loadStringContent(widget.request.html);
    } catch (_) {
      if (mounted) setState(() => _problem = true);
    }
  }

  Future<void> _enableEditing() async {
    try {
      await _controller.executeScript('window.__legalEditor && window.__legalEditor.enable()');
    } catch (_) {
      // The page went away under the call.
    }
  }

  void _onMessage(Object? message) {
    if (message is! Map) return;
    switch (message['t']) {
      case 'dirty':
        widget.bridge.onDirty?.call();
      case 'select':
        widget.bridge.onSelect?.call(LegalSelection.fromMessage(message));
    }
  }

  @override
  void didUpdateWidget(LegalWebPreview old) {
    super.didUpdateWidget(old);
    if (_ready) widget.bridge.editor = this;
    if (_ready && old.request != widget.request) unawaited(_controller.loadStringContent(widget.request.html));
  }

  @override
  void dispose() {
    if (identical(widget.bridge.editor, this)) widget.bridge.editor = null;
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    unawaited(_controller.dispose());
    super.dispose();
  }

  @override
  Future<String?> serialize(String customJs) async {
    final result = await _controller.executeScript(
      'window.__legalEditor ? window.__legalEditor.serialize(${jsonEncode(customJs)}) : null',
    );
    return result is String ? result : null;
  }

  @override
  Future<void> dismiss() async {
    await _controller.executeScript('window.__legalEditor && window.__legalEditor.dismiss()');
  }

  @override
  Future<void> modify(String op, [Object? value]) async {
    await _controller.executeScript('window.__legalEditor && window.__legalEditor.modify(${jsonEncode(op)}, ${jsonEncode(value)})');
  }

  @override
  Future<void> placeMedia(String targetId, Map<String, String> media, {required bool edit}) async {
    await _controller.executeScript(
      'window.__legalEditor && window.__legalEditor.placeMedia(${jsonEncode(targetId)}, ${jsonEncode(media)}, $edit)',
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_problem) return LegalNativePreview(html: widget.request.html);
    if (!_ready) return const ColoredBox(color: Tw.white);
    return Webview(_controller);
  }
}
