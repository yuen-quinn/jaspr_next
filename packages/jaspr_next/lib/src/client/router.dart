import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:http/http.dart' as http;
import 'package:jaspr/client.dart';
import 'package:universal_web/web.dart' as web;

import '../router_api.dart';

const _startMarker = 'nj:s:';
const _endMarker = 'nj:e:';
const _routerCacheTtl = Duration(seconds: 30);

/// Controls soft navigation, prefetching and the router cache.
class DomRouterController extends RouterController {
  RouteState _state = const RouteState(pathname: '/');
  List<String> _segments = const [];
  List<({String path, String? loading})> _routes = const [];
  List<String> _locales = const [];
  final Map<String, ({DateTime at, Map<String, dynamic> data})> _cache = {};
  bool _started = false;
  int _loadingCount = 0;
  final Set<String> _prefetched = {};

  @override
  RouteState get state => _state;

  void start() {
    if (_started) return;
    _started = true;
    _installStyle();
    _routes = _readRoutes();
    _locales = _readLocales();
    _segments = _collectSegments();
    _state = _stateFromUri(Uri.parse(web.window.location.href));
    _attachListeners();
    _installBridge();
    notifyListeners();
  }

  /// Navigates to [href], performing a soft navigation for same-origin URLs.
  @override
  Future<void> navigate(
    String href, {
    bool replace = false,
    bool scroll = true,
  }) async {
    final current = Uri.parse(web.window.location.href);
    final target = current.resolve(href);
    if (!_canSoftNavigate(current, target)) {
      web.window.location.href = target.toString();
      return;
    }
    if (target.path == current.path &&
        target.query == current.query &&
        target.fragment.isNotEmpty) {
      web.window.location.href = target.toString();
      return;
    }
    _setLoading(true);
    _showLoading(target.path);
    await _navigateTo(
      target,
      segments: _segments,
      history: replace ? _HistoryMode.replace : _HistoryMode.push,
      scroll: scroll,
    );
  }

  /// Refreshes the current route without scrolling.
  @override
  Future<void> refresh() =>
      navigate(web.window.location.href, replace: true, scroll: false);

  /// Retries the current segment after an error boundary.
  @override
  Future<void> reset() => refresh();

  @override
  void back() => web.window.history.back();
  @override
  void forward() => web.window.history.forward();

  /// Prefetches [href] into the router cache.
  @override
  Future<void> prefetch(String href) async {
    final current = Uri.parse(web.window.location.href);
    final target = current.resolve(href);
    if (!_canSoftNavigate(current, target)) return;
    final key = _cacheKey(target);
    if (_prefetched.contains(key)) return;
    _prefetched.add(key);
    if (_cacheHit(key) != null) return;
    try {
      final data = await _fetchNav(target, _segments);
      if (data != null && data['type'] == 'segment') {
        _cache[key] = (at: DateTime.now(), data: data);
      }
    } catch (_) {
      _prefetched.remove(key);
    }
  }

  /// Invokes a server action by name and returns its JSON result.
  @override
  Future<Object?> invokeAction(String name, Map<String, dynamic> args) async {
    final endpoint = name.startsWith('/_nj/action/')
        ? name
        : '/_nj/action/${Uri.encodeComponent(name)}';
    final current = Uri.parse(web.window.location.href);
    final response = await http.post(
      current.resolve(endpoint),
      headers: const {
        'accept': 'application/json',
        'content-type': 'application/json',
        'x-nj-action': '1',
      },
      body: jsonEncode(args),
    );
    Map<String, dynamic>? data;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map) data = decoded.cast<String, dynamic>();
    } catch (_) {}
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        data == null ||
        data['ok'] == false) {
      throw StateError(
        data?['error']?.toString() ?? 'Action failed (${response.statusCode})',
      );
    }
    if (data['redirect'] case final String redirect when redirect.isNotEmpty) {
      await navigate(redirect);
    }
    return data['result'];
  }

  Future<void> _navigateTo(
    Uri target, {
    required List<String> segments,
    required _HistoryMode history,
    required bool scroll,
  }) async {
    final key = _cacheKey(target);
    Map<String, dynamic>? data;
    try {
      data = _cacheHit(key);
      if (data == null) {
        data = await _fetchNav(target, segments);
        if (data != null && data['type'] == 'segment') {
          _cache[key] = (at: DateTime.now(), data: data);
        }
      }
      if (data == null || data['type'] != 'segment') {
        _hardNavigate(target);
        return;
      }
      final replaceKey = data['replace'];
      final html = data['html'];
      if (html is! String) {
        _hardNavigate(target);
        return;
      }
      var needsHydration = html.contains('<!--@') || html.contains('<!--/@');
      if (replaceKey is! String || !_replaceSegment(replaceKey, html)) {
        _hardNavigate(target);
        return;
      }
      final replacements = data['replacements'];
      if (replacements is List) {
        for (final replacement in replacements) {
          if (replacement is! Map) continue;
          final key = replacement['key'];
          final replacementHtml = replacement['html'];
          if (key is! String || replacementHtml is! String) continue;
          if (!_replaceSegment(key, replacementHtml)) {
            _hardNavigate(target);
            return;
          }
          if (replacementHtml.contains('<!--@') ||
              replacementHtml.contains('<!--/@')) {
            needsHydration = true;
          }
        }
      }
      _applyHead(data);
      final nextSegments = switch (data['state']) {
        final List list => [for (final entry in list) '$entry'],
        _ => segments,
      };
      _segments = nextSegments;
      if (history == _HistoryMode.push) {
        web.window.history.pushState(
          jsonEncode(nextSegments).toJS,
          '',
          target.toString(),
        );
      } else if (history == _HistoryMode.replace) {
        web.window.history.replaceState(
          jsonEncode(nextSegments).toJS,
          '',
          target.toString(),
        );
      }
      _state = _stateFromUri(
        target,
        segments: nextSegments,
        locale: data['locale'] as String?,
        lang: data['lang'] as String?,
        dir: data['dir'] as String?,
        title: data['title'] as String?,
        description: data['description'] as String?,
        meta: _stringMap(data['meta']),
      );
      if (scroll) web.window.scrollTo(0.toJS, 0);
      web.document.dispatchEvent(web.Event('jasprnext:navigate'));
      notifyListeners();
      if (needsHydration) _remountClientApp();
    } catch (_) {
      _hardNavigate(target);
    } finally {
      _setLoading(false);
    }
  }

  void _hardNavigate(Uri target) {
    web.window.location.href = target.toString();
  }

  bool _canSoftNavigate(Uri current, Uri target) {
    if (target.origin != current.origin) return false;
    if (target.scheme != 'http' && target.scheme != 'https') return false;
    if (target.path.startsWith('/_nj/')) return false;
    final last = target.path.split('/').last;
    if (last.contains('.') && !last.endsWith('.html')) return false;
    return true;
  }

  Map<String, dynamic>? _cacheHit(String key) {
    final entry = _cache[key];
    if (entry == null) return null;
    if (DateTime.now().difference(entry.at) > _routerCacheTtl) {
      _cache.remove(key);
      return null;
    }
    return entry.data;
  }

  String _cacheKey(Uri target) =>
      '${target.toString()}|${web.window.location.pathname}';

  Future<Map<String, dynamic>?> _fetchNav(
    Uri target,
    List<String> segments,
  ) async {
    final response = await http.get(
      target,
      headers: {
        'accept': 'application/json',
        'x-jasprnext-nav': '1',
        'x-jasprnext-from': web.window.location.pathname,
        'x-jasprnext-segments': Uri.encodeComponent(jsonEncode(segments)),
      },
    );
    if (response.statusCode < 200 || response.statusCode >= 300) return null;
    final contentType = response.headers['content-type'] ?? '';
    if (!contentType.contains('application/json')) return null;
    final decoded = jsonDecode(response.body);
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return decoded.cast<String, dynamic>();
    return null;
  }

  RouteState _stateFromUri(
    Uri uri, {
    List<String>? segments,
    String? locale,
    String? lang,
    String? dir,
    String? title,
    String? description,
    Map<String, String> meta = const {},
  }) {
    final path = uri.path.isEmpty ? '/' : uri.path;
    final match = _matchRoute(path);
    final resolvedLocale = locale ?? _localeFromPath(path) ?? '';
    return RouteState(
      pathname: path,
      search: uri.hasQuery ? '?${uri.query}' : '',
      query: uri.queryParameters,
      params: match?.params ?? const {},
      segments: segments ?? _segments,
      locale: resolvedLocale,
      lang: lang ?? resolvedLocale,
      dir: dir ?? '',
      title: title ?? _state.title,
      description: description ?? _state.description,
      meta: meta.isNotEmpty ? meta : _state.meta,
    );
  }

  String? _localeFromPath(String path) {
    if (_locales.isEmpty) return null;
    final segments = path.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty) return null;
    final first = segments.first.toLowerCase();
    for (final locale in _locales) {
      if (locale.toLowerCase() == first) return locale;
    }
    return null;
  }

  String _stripLocale(String path) {
    final locale = _localeFromPath(path);
    if (locale == null) return path;
    final segments = path.split('/').where((s) => s.isNotEmpty).toList();
    final rest = segments.skip(1).toList();
    return rest.isEmpty ? '/' : '/${rest.join('/')}';
  }

  ({Map<String, String> params, String? loading})? _matchRoute(String path) {
    var canonical = _stripLocale(path);
    if (canonical.length > 1 && canonical.endsWith('/')) {
      canonical = canonical.substring(0, canonical.length - 1);
    }
    final pathSegments = canonical
        .split('/')
        .where((s) => s.isNotEmpty)
        .toList();
    ({Map<String, String> params, String? loading, int score})? best;
    for (final route in _routes) {
      final matched = _matchPattern(route.path, pathSegments);
      if (matched == null) continue;
      final score = _patternScore(route.path);
      if (best == null || score > best.score) {
        best = (params: matched, loading: route.loading, score: score);
      }
    }
    return best == null ? null : (params: best.params, loading: best.loading);
  }

  Map<String, String>? _matchPattern(String pattern, List<String> segments) {
    final parts = pattern.split('/').where((s) => s.isNotEmpty).toList();
    final params = <String, String>{};
    var index = 0;
    for (final raw in parts) {
      final optionalCatchAll = raw.startsWith('[[') && raw.endsWith(']]');
      if (optionalCatchAll || (raw.startsWith('[') && raw.endsWith(']'))) {
        final inner = optionalCatchAll
            ? raw.substring(2, raw.length - 2)
            : raw.substring(1, raw.length - 1);
        if (inner.startsWith('...')) {
          final name = inner.substring(3);
          if (optionalCatchAll && index == segments.length) continue;
          if (!optionalCatchAll && index >= segments.length) return null;
          params[name] = segments.sublist(index).join('/');
          index = segments.length;
        } else {
          if (index >= segments.length) return null;
          params[inner] = segments[index++];
        }
      } else {
        if (index >= segments.length || segments[index] != raw) return null;
        index++;
      }
    }
    return index == segments.length ? params : null;
  }

  int _patternScore(String pattern) {
    var score = 0;
    for (final raw in pattern.split('/').where((s) => s.isNotEmpty)) {
      if (raw.startsWith('[[')) {
        score += 1;
      } else if (raw.startsWith('[...')) {
        score += 2;
      } else if (raw.startsWith('[')) {
        score += 3;
      } else {
        score += 4;
      }
    }
    return score;
  }

  List<({String path, String? loading})> _readRoutes() {
    final el = web.document.getElementById('nj-routes');
    if (el == null || el.textContent == null) return const [];
    try {
      final decoded = jsonDecode(el.textContent!);
      if (decoded is! List) return const [];
      return [
        for (final entry in decoded)
          if (entry is Map)
            (path: '${entry['path']}', loading: entry['loading'] as String?),
      ];
    } catch (_) {
      return const [];
    }
  }

  List<String> _readLocales() {
    final el = web.document.getElementById('nj-i18n');
    if (el == null || el.textContent == null) return const [];
    try {
      final decoded = jsonDecode(el.textContent!);
      if (decoded is Map && decoded['locales'] is List) {
        return [for (final locale in decoded['locales'] as List) '$locale'];
      }
    } catch (_) {}
    return const [];
  }

  void _attachListeners() {
    web.EventStreamProviders.clickEvent.forTarget(web.document).listen((event) {
      if (event.defaultPrevented ||
          event.button != 0 ||
          event.metaKey ||
          event.ctrlKey ||
          event.shiftKey ||
          event.altKey) {
        return;
      }
      final target = event.target;
      if (target == null) return;
      final element = _asElement(target);
      final reset = element?.closest('[data-nj-error-reset]');
      if (reset != null) {
        event.preventDefault();
        refresh();
        return;
      }
      final anchor = element?.closest('a[href]');
      if (anchor == null) return;
      final anchorTarget = anchor.getAttribute('target');
      if (anchorTarget != null &&
          anchorTarget.isNotEmpty &&
          anchorTarget != '_self') {
        return;
      }
      if (anchor.hasAttribute('download') ||
          anchor.hasAttribute('data-nj-reload')) {
        return;
      }
      final href = anchor.getAttribute('href');
      if (href == null || href.isEmpty || href.startsWith('#')) return;
      final current = Uri.parse(web.window.location.href);
      final targetUri = current.resolve(href);
      if (!_canSoftNavigate(current, targetUri)) return;
      if (targetUri.path == current.path &&
          targetUri.query == current.query &&
          targetUri.fragment.isNotEmpty) {
        return;
      }
      event.preventDefault();
      navigate(
        targetUri.toString(),
        replace: anchor.hasAttribute('data-nj-replace'),
        scroll: anchor.getAttribute('data-nj-scroll') != 'false',
      );
    });

    web.EventStreamProviders.mouseOverEvent.forTarget(web.document).listen((
      event,
    ) {
      final target = event.target;
      if (target == null) return;
      final anchor = _asElement(target)?.closest('a[href]');
      if (anchor == null) return;
      if (anchor.getAttribute('data-nj-prefetch') == 'false') return;
      if (!anchor.hasAttribute('data-nj-link')) return;
      final href = anchor.getAttribute('href');
      if (href == null || href.isEmpty) return;
      prefetch(href);
    });

    web.EventStreamProviders.submitEvent.forTarget(web.document).listen((
      event,
    ) {
      final form = _asForm(event.target);
      if (form == null || form.hasAttribute('data-nj-reload')) return;
      final target = form.getAttribute('target');
      if (target != null && target.isNotEmpty && target != '_self') return;
      if ((form.getAttribute('method') ?? 'get').toLowerCase() != 'post') {
        return;
      }
      final enctype = (form.getAttribute('enctype') ?? '').toLowerCase();
      if (enctype.startsWith('multipart/form-data')) return;
      final actionAttr = form.getAttribute('action');
      if (actionAttr == null) return;
      final current = Uri.parse(web.window.location.href);
      final actionUri = current.resolve(actionAttr);
      if (actionUri.origin != current.origin ||
          !actionUri.path.startsWith('/_nj/action/')) {
        return;
      }
      event.preventDefault();
      _submitActionForm(form, actionUri);
    });

    web.document.addEventListener(
      'jasprnext:hydrate',
      ((web.Event event) {
        _remountClientApp();
      }).toJS,
    );

    web.EventStreamProviders.popStateEvent.forTarget(web.window).listen((
      event,
    ) {
      List<String>? segments;
      final raw = event.state.dartify();
      if (raw is String) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is List) {
            segments = [for (final entry in decoded) '$entry'];
          }
        } catch (_) {}
      } else if (raw is List) {
        segments = [for (final entry in raw) '$entry'];
      }
      final target = Uri.parse(web.window.location.href);
      _setLoading(true);
      _navigateTo(
        target,
        segments: segments ?? _segments,
        history: _HistoryMode.none,
        scroll: false,
      );
    });
  }

  Future<void> _submitActionForm(
    web.HTMLFormElement form,
    Uri actionUri,
  ) async {
    form.querySelector('[data-nj-action-error]')?.remove();
    final fields = <String, String>{};
    final controls = form.querySelectorAll('input, select, textarea');
    for (var i = 0; i < controls.length; i++) {
      final node = controls.item(i);
      final element = node == null ? null : _asElement(node);
      if (element == null) continue;
      final name = element.getAttribute('name');
      if (name == null || name.isEmpty) continue;
      if (element.hasAttribute('disabled')) continue;
      final tag = element.tagName.toLowerCase();
      if (tag == 'input') {
        final input = element as web.HTMLInputElement;
        final type = (element.getAttribute('type') ?? 'text').toLowerCase();
        if ((type == 'checkbox' || type == 'radio') && !input.checked) continue;
        if (type == 'submit' || type == 'button' || type == 'file') continue;
        fields[name] = input.value;
      } else if (tag == 'select') {
        fields[name] = (element as web.HTMLSelectElement).value;
      } else if (tag == 'textarea') {
        fields[name] = (element as web.HTMLTextAreaElement).value;
      }
    }
    _setLoading(true);
    try {
      final response = await http.post(
        actionUri,
        headers: const {
          'accept': 'application/json',
          'content-type': 'application/x-www-form-urlencoded',
          'x-nj-action': '1',
        },
        body: Uri(queryParameters: fields).query,
      );
      Map<String, dynamic>? data;
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) data = decoded.cast<String, dynamic>();
      } catch (_) {}
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data != null &&
          data['ok'] != false) {
        _cache.clear();
        final redirect = data['redirect'];
        if (redirect is String && redirect.isNotEmpty) {
          await navigate(redirect);
        } else {
          await refresh();
        }
        return;
      }
      if (data != null) {
        final message =
            '${data['error'] ?? 'Action failed (${response.statusCode})'}';
        final error =
            web.document.createElement('p') as web.HTMLParagraphElement;
        error.setAttribute('data-nj-action-error', '');
        error.className = 'mt-2 text-sm text-red-600';
        error.textContent = message;
        form.appendChild(error);
        web.document.dispatchEvent(
          web.CustomEvent(
            'jasprnext:action-error',
            web.CustomEventInit(detail: message.toJS),
          ),
        );
      } else {
        form.submit();
      }
    } catch (_) {
      form.submit();
    } finally {
      _setLoading(false);
    }
  }

  void _installBridge() {
    final bridge = JSObject();
    bridge.setProperty(
      'navigate'.toJS,
      ((String url, JSAny? _) {
        navigate(url);
      }).toJS,
    );
    void bridgeRefresh() {
      refresh();
    }

    void bridgeReset() {
      reset();
    }

    bridge.setProperty('refresh'.toJS, bridgeRefresh.toJS);
    bridge.setProperty('reset'.toJS, bridgeReset.toJS);
    bridge.setProperty(
      'invokeAction'.toJS,
      ((String name, JSAny? args) {
        final dartArgs = args?.dartify();
        final map = dartArgs is Map
            ? dartArgs.map((key, value) => MapEntry('$key', value))
            : <String, dynamic>{};
        return invokeAction(name, map).then((value) => value.jsify()).toJS;
      }).toJS,
    );
    globalContext.setProperty('__jasprNextDart'.toJS, bridge);
  }

  void _installStyle() {
    if (web.document.getElementById('nj-runtime-style') != null) return;
    final style = web.document.createElement('style') as web.HTMLStyleElement;
    style.id = 'nj-runtime-style';
    style.textContent =
        'html.nj-loading::before{content:"";position:fixed;top:0;left:0;'
        'width:100%;height:3px;z-index:99999;background:linear-gradient(90deg,'
        '#2457d6,#7aa2ff);animation:nj-progress 1s ease-in-out infinite}'
        '@keyframes nj-progress{0%{transform:scaleX(0);transform-origin:0 0}'
        '50%{transform:scaleX(.7);transform-origin:0 0}'
        '100%{transform:scaleX(1);transform-origin:1 0}}';
    web.document.head?.appendChild(style);
  }

  void _setLoading(bool on) {
    _loadingCount += on ? 1 : -1;
    if (_loadingCount < 0) _loadingCount = 0;
    web.document.documentElement?.classList.toggle(
      'nj-loading',
      _loadingCount > 0,
    );
  }

  web.Element? _asElement(web.EventTarget? target) {
    if (target == null) return null;
    try {
      return target as web.Element;
    } catch (_) {
      return null;
    }
  }

  web.HTMLFormElement? _asForm(web.EventTarget? target) {
    if (target == null) return null;
    try {
      return target as web.HTMLFormElement;
    } catch (_) {
      return null;
    }
  }

  List<String> _collectSegments() {
    final stack = <String>[];
    var best = <String>[];
    final root = web.document.body ?? web.document.documentElement!;
    final iterator = web.document.createNodeIterator(
      root,
      128 /* NodeFilter.SHOW_COMMENT */,
    );
    while (true) {
      final node = iterator.nextNode();
      if (node == null) break;
      final data = node.textContent ?? '';
      if (data.startsWith(_startMarker)) {
        stack.add(data.substring(_startMarker.length));
        if (stack.length >= best.length) best = List.of(stack);
      } else if (data.startsWith(_endMarker)) {
        final key = data.substring(_endMarker.length);
        for (var i = stack.length - 1; i >= 0; i--) {
          if (stack[i] == key) {
            stack.removeRange(i, stack.length);
            break;
          }
        }
      }
    }
    return best;
  }

  web.Node? _findComment(String data) {
    final root = web.document.body ?? web.document.documentElement!;
    final iterator = web.document.createNodeIterator(
      root,
      128 /* NodeFilter.SHOW_COMMENT */,
    );
    while (true) {
      final node = iterator.nextNode();
      if (node == null) return null;
      if ((node.textContent ?? '') == data) return node;
    }
  }

  bool _replaceSegment(String key, String html) {
    final start = _findComment('$_startMarker$key');
    final end = _findComment('$_endMarker$key');
    if (start == null || end == null) return false;
    final parent = start.parentNode;
    if (parent == null) return false;
    final nodes = <web.Node>[];
    web.Node? node = start;
    while (node != null) {
      nodes.add(node);
      if (node == end) break;
      node = node.nextSibling;
    }
    if (node != end) return false;
    final fragment = web.document.createRange().createContextualFragment(
      html.toJS,
    );
    parent.insertBefore(fragment, start);
    for (final old in nodes) {
      old.parentNode?.removeChild(old);
    }
    return true;
  }

  void _showLoading(String pathname) {
    if (_segments.isEmpty) return;
    final match = _matchRoute(pathname);
    final key = match?.loading;
    if (key == null) return;
    final template = web.document.querySelector(
      'template[data-nj-loading="$key"]',
    );
    if (template == null) return;
    final htmlTemplate = template as web.HTMLTemplateElement;
    final pageKey = _segments.last;
    final start = _findComment('$_startMarker$pageKey');
    final end = _findComment('$_endMarker$pageKey');
    if (start == null || end == null) return;
    final parent = start.parentNode;
    if (parent == null || start.parentNode != end.parentNode) return;
    final oldNodes = <web.Node>[];
    web.Node? node = start.nextSibling;
    while (node != null && node != end) {
      oldNodes.add(node);
      node = node.nextSibling;
    }
    if (node != end) return;
    parent.insertBefore(htmlTemplate.content.cloneNode(true), end);
    for (final old in oldNodes) {
      old.parentNode?.removeChild(old);
    }
  }

  void _applyHead(Map<String, dynamic> data) {
    if (data['title'] is String) {
      web.document.title = data['title'] as String;
    }
    if (data.containsKey('description')) {
      _setMeta('description', data['description'] as String?);
    }
    final meta = data['meta'];
    if (meta is Map) {
      for (final entry in meta.entries) {
        _setMeta('${entry.key}', entry.value?.toString());
      }
    }
    if (data['lang'] is String && (data['lang'] as String).isNotEmpty) {
      web.document.documentElement?.setAttribute(
        'lang',
        data['lang'] as String,
      );
    }
    if (data['dir'] is String && (data['dir'] as String).isNotEmpty) {
      web.document.documentElement?.setAttribute('dir', data['dir'] as String);
    }
  }

  void _setMeta(String name, String? content) {
    final head = web.document.head;
    if (head == null) return;
    final existing = head.querySelector('meta[name="$name"]');
    if (content == null) {
      existing?.remove();
      return;
    }
    if (existing != null) {
      existing.setAttribute('content', content);
      return;
    }
    final meta = web.document.createElement('meta') as web.HTMLMetaElement;
    meta.setAttribute('name', name);
    meta.setAttribute('content', content);
    head.appendChild(meta);
  }

  Map<String, String> _stringMap(Object? value) {
    if (value is! Map) return const {};
    return {
      for (final entry in value.entries) '${entry.key}': '${entry.value}',
    };
  }
}

enum _HistoryMode { push, replace, none }

RouterController? _activeClientController;

/// Re-mounts the Jaspr client root so newly navigated `@client` islands hydrate.
void _remountClientApp() {
  final controller = _activeClientController;
  if (controller == null) return;
  final binding = ClientAppBinding.ensureInitialized();
  binding.detachRootComponent();
  runApp(JasprNextClientApp(controller: controller));
}

/// Root client component: provides router state and hydrates `@client` islands.
class JasprNextClientApp extends StatefulComponent {
  const JasprNextClientApp({
    super.key,
    this.child = const ClientApp(),
    this.controller,
  });

  final Component child;
  final RouterController? controller;

  @override
  State<JasprNextClientApp> createState() => _JasprNextClientAppState();
}

class _JasprNextClientAppState extends State<JasprNextClientApp> {
  late final RouterController _controller;

  @override
  void initState() {
    super.initState();
    _controller = component.controller ?? (DomRouterController()..start());
    _activeClientController = _controller;
    _controller.addListener(_onRouteChange);
  }

  void _onRouteChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onRouteChange);
    super.dispose();
  }

  @override
  Component build(BuildContext context) {
    return RouterScope(
      controller: _controller,
      state: _controller.state,
      child: component.child,
    );
  }
}

/// Starts the Jaspr client app with jaspr_next's router runtime installed.
void runJasprNextClient({Component? child}) {
  runApp(JasprNextClientApp(child: child ?? const ClientApp()));
}
