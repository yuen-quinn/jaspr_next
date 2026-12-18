/// Browser runtime for client-side navigation between server-rendered pages.
///
/// Served by the handler at `/_nj/client.js` and loaded with `defer`.
const String clientRuntimeJs = r'''
(function () {
  if (window.__jasprNext) return;
  window.__jasprNext = true;
  var START = 'nj:s:', END = 'nj:e:', state = [];

  function walkComments(fn) {
    var w = document.createTreeWalker(document.body, NodeFilter.SHOW_COMMENT, null), n;
    while ((n = w.nextNode())) {
      if (fn(n)) return n;
    }
    return null;
  }

  function collectState() {
    var stack = [], best = [];
    walkComments(function (n) {
      var d = n.data;
      if (d.indexOf(START) === 0) {
        stack.push(d.slice(START.length));
        if (stack.length >= best.length) best = stack.slice();
      } else if (d.indexOf(END) === 0) {
        var key = d.slice(END.length);
        for (var i = stack.length - 1; i >= 0; i--) {
          if (stack[i] === key) { stack.splice(i); break; }
        }
      }
      return false;
    });
    return best;
  }
  state = collectState();
  if (!state.length) return;

  var routes = [];
  var i18n = null;
  try {
    var i18nEl = document.getElementById('nj-i18n');
    if (i18nEl) i18n = JSON.parse(i18nEl.textContent || 'null');
  } catch (_) { i18n = null; }
  function stripLocale(path) {
    if (!i18n || !i18n.locales || !i18n.locales.length) return path;
    var segs = path.split('/').filter(function (s) { return s.length; });
    if (!segs.length) return path;
    var first = segs[0].toLowerCase();
    for (var i = 0; i < i18n.locales.length; i++) {
      if (i18n.locales[i].toLowerCase() === first) {
        var rest = segs.slice(1);
        return rest.length ? '/' + rest.join('/') : '/';
      }
    }
    return path;
  }
  try {
    var el = document.getElementById('nj-routes');
    if (el) {
      var parsed = JSON.parse(el.textContent || '[]');
      for (var i = 0; i < parsed.length; i++) {
        var out = '^', segs = parsed[i].path.split('/').filter(function (s) { return s.length; });
        for (var j = 0; j < segs.length; j++) {
          var s = segs[j], last = s.charAt(s.length - 1);
          out += '/';
          if (s.indexOf('[...') === 0 && last === ']') out += '.+';
          else if (s.charAt(0) === '[' && last === ']') out += '[^/]+';
          else out += s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
        }
        if (!segs.length) out += '/';
        routes.push({ loading: parsed[i].loading, regex: new RegExp(out + '$') });
      }
    }
  } catch (_) { routes = []; }

  function findComment(data) {
    return walkComments(function (n) { return n.data === data; });
  }
  function nodesBetween(start, end) {
    var nodes = [], n = start.nextSibling;
    while (n && n !== end) { nodes.push(n); n = n.nextSibling; }
    return n === end ? nodes : null;
  }
  function fragment(html) {
    return document.createRange().createContextualFragment(html);
  }
  function showLoading(pathname) {
    if (!routes.length) return;
    var path = stripLocale(pathname);
    if (path.length > 1 && path.charAt(path.length - 1) === '/') path = path.slice(0, -1);
    var key = null;
    for (var i = 0; i < routes.length; i++) {
      if (routes[i].regex.test(path)) { key = routes[i].loading; break; }
    }
    if (!key) return;
    var tpl = document.querySelector('template[data-nj-loading="' + key + '"]');
    if (!tpl) return;
    var pageKey = state[state.length - 1], start = findComment(START + pageKey), end = findComment(END + pageKey);
    if (!start || !end || start.parentNode !== end.parentNode) return;
    var nodes = nodesBetween(start, end);
    if (!nodes) return;
    start.parentNode.insertBefore(fragment(tpl.innerHTML), end);
    for (var j = 0; j < nodes.length; j++) nodes[j].remove();
  }
  function replaceSegment(key, html) {
    var start = findComment(START + key), end = findComment(END + key);
    if (!start || !end || !start.parentNode) return false;
    var parent = start.parentNode, nodes = [], n = start;
    while (n) { nodes.push(n); if (n === end) break; n = n.nextSibling; }
    if (n !== end) return false;
    parent.insertBefore(fragment(html), start);
    for (var i = 0; i < nodes.length; i++) nodes[i].remove();
    return true;
  }
  function setMeta(name, content) {
    var el = document.head.querySelector('meta[name="' + name + '"]');
    if (content == null) { if (el) el.remove(); return; }
    if (!el) {
      el = document.createElement('meta');
      el.setAttribute('name', name);
      document.head.appendChild(el);
    }
    el.setAttribute('content', content);
  }
  function applyHead(data) {
    if (typeof data.title === 'string') document.title = data.title;
    if (data.description !== undefined) setMeta('description', data.description);
    if (data.meta) {
      for (var k in data.meta) {
        if (Object.prototype.hasOwnProperty.call(data.meta, k)) setMeta(k, data.meta[k]);
      }
    }
    if (typeof data.lang === 'string' && data.lang) document.documentElement.lang = data.lang;
    if (typeof data.dir === 'string' && data.dir) document.documentElement.dir = data.dir;
  }

  var loadingCount = 0;
  function setLoading(on) {
    loadingCount += on ? 1 : -1;
    if (loadingCount < 0) loadingCount = 0;
    document.documentElement.classList.toggle('nj-loading', loadingCount > 0);
  }
  function actionEndpoint(name) {
    var v = String(name);
    return v.indexOf('/_nj/action/') === 0 ? v : '/_nj/action/' + encodeURIComponent(v);
  }
  function postAction(endpoint, body, contentType) {
    return fetch(endpoint, {
      method: 'POST', credentials: 'same-origin',
      headers: { 'accept': 'application/json', 'content-type': contentType, 'x-nj-action': '1' },
      body: body
    }).then(function (res) {
      return res.text().then(function (text) {
        var data = null;
        try { data = JSON.parse(text); } catch (_) {}
        if (!res.ok || !data || data.ok === false) {
          var err = new Error(data && data.error ? data.error : 'Action failed (' + res.status + ')');
          err.status = res.status; err.data = data;
          throw err;
        }
        return data;
      });
    });
  }
  function navigate(url, push) {
    if (window.__jasprNextDart && window.__jasprNextDart.navigate) {
      window.__jasprNextDart.navigate(url, push);
      return;
    }
    var target = new URL(url, location.href);
    if (target.origin !== location.origin) { window.location.href = target.href; return; }
    setLoading(true);
    showLoading(target.pathname);
    fetch(target.href, {
      method: 'GET', credentials: 'same-origin',
      headers: {
        'accept': 'application/json', 'x-jasprnext-nav': '1',
        'x-jasprnext-segments': encodeURIComponent(JSON.stringify(state))
      }
    }).then(function (res) {
      var type = res.headers.get('content-type') || '';
      if (!res.ok || res.redirected || type.indexOf('application/json') === -1) {
        window.location.href = res.redirected ? res.url : target.href;
        return null;
      }
      return res.json();
    }).then(function (data) {
      if (!data) return;
      if (data.type !== 'segment' || !data.replace || !data.html || !replaceSegment(data.replace, data.html)) {
        window.location.href = target.href;
        return;
      }
      applyHead(data);
      if (data.state && data.state.length) state = data.state;
      if (push) history.pushState({ nj: true }, '', target.href);
      window.scrollTo(0, 0);
      document.dispatchEvent(new CustomEvent('jasprnext:navigate', { detail: { url: target.href } }));
      setLoading(false);
    }).catch(function () { window.location.href = target.href; });
  }

  document.addEventListener('click', function (e) {
    if (window.__jasprNextDart) return;
    if (e.defaultPrevented || e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
    var reset = e.target && e.target.closest ? e.target.closest('[data-nj-error-reset]') : null;
    if (reset) {
      e.preventDefault();
      navigate(location.href, false);
      return;
    }
    var a = e.target && e.target.closest ? e.target.closest('a[href]') : null;
    if (!a || (a.target && a.target !== '_self')) return;
    if (a.hasAttribute('download') || a.hasAttribute('data-nj-reload')) return;
    var href = a.getAttribute('href'), url;
    if (!href || href.charAt(0) === '#') return;
    try { url = new URL(a.href, location.href); } catch (_) { return; }
    if (url.origin !== location.origin) return;
    if (url.protocol !== 'http:' && url.protocol !== 'https:') return;
    if (url.pathname.indexOf('/_nj/') === 0) return;
    if (url.pathname === location.pathname && url.search === location.search && url.hash) return;
    if (/\.[a-z0-9]+$/i.test(url.pathname) && !/\.html?$/i.test(url.pathname)) return;
    e.preventDefault();
    navigate(url.href, true);
  });

  document.addEventListener('submit', function (e) {
    if (window.__jasprNextDart) return;
    if (e.defaultPrevented) return;
    var form = e.target;
    if (!form || form.tagName !== 'FORM' || form.hasAttribute('data-nj-reload')) return;
    if (form.target && form.target !== '_self') return;
    if ((form.getAttribute('method') || 'get').toLowerCase() !== 'post') return;
    if ((form.getAttribute('enctype') || '').toLowerCase().indexOf('multipart/form-data') === 0) return;
    var actionAttr = form.getAttribute('action'), target;
    if (!actionAttr) return;
    try { target = new URL(actionAttr, location.href); } catch (_) { return; }
    if (target.origin !== location.origin || target.pathname.indexOf('/_nj/action/') !== 0) return;
    e.preventDefault();
    var prev = form.querySelector('[data-nj-action-error]');
    if (prev) prev.remove();
    var params = new URLSearchParams();
    new FormData(form).forEach(function (value, key) {
      if (typeof value === 'string') params.append(key, value);
    });
    setLoading(true);
    postAction(target.href, params.toString(), 'application/x-www-form-urlencoded')
      .then(function (data) {
        setLoading(false);
        if (data && typeof data.redirect === 'string' && data.redirect) navigate(data.redirect, true);
        else navigate(location.href, false);
      })
      .catch(function (error) {
        setLoading(false);
        if (error && error.data) {
          var p = document.createElement('p');
          p.setAttribute('data-nj-action-error', '');
          p.className = 'mt-2 text-sm text-red-600';
          p.textContent = error.message || 'Action failed';
          form.appendChild(p);
          document.dispatchEvent(new CustomEvent('jasprnext:action-error', {
            detail: { message: error.message || 'Action failed', status: error.status || 0 }
          }));
          return;
        }
        form.submit();
      });
  });

  try {
    var devEl = document.getElementById('nj-dev');
    if (devEl) {
      var devVersion = (JSON.parse(devEl.textContent || '{}').version) || '';
      var devFailed = false;
      function showDevError(message) {
        var old = document.getElementById('nj-dev-error');
        if (old) old.remove();
        var box = document.createElement('pre');
        box.id = 'nj-dev-error';
        box.setAttribute('data-nj-dev-error', '');
        box.textContent = message;
        box.style.cssText = 'position:fixed;z-index:100000;left:0;right:0;bottom:0;'
          + 'max-height:40vh;overflow:auto;margin:0;padding:12px;background:#1b1b1b;'
          + 'color:#ffb4b4;font:12px/1.5 monospace;border-top:2px solid #d33;';
        document.body.appendChild(box);
      }
      window.addEventListener('error', function (event) {
        showDevError((event.error && event.error.stack) || event.message || 'Runtime error');
      });
      window.addEventListener('unhandledrejection', function (event) {
        var reason = event.reason;
        showDevError((reason && reason.stack) || String(reason || 'Unhandled rejection'));
      });
      setInterval(function () {
        fetch('/_nj/dev/version', { cache: 'no-store' })
          .then(function (res) { return res.ok ? res.json() : null; })
          .then(function (data) {
            if (!data) return;
            if (devFailed || (data.version && devVersion && data.version !== devVersion)) {
              window.location.reload();
              return;
            }
            devFailed = false;
            devVersion = data.version || devVersion;
          })
          .catch(function () { devFailed = true; });
      }, 1000);
    }
  } catch (_) {}

  window.addEventListener('popstate', function () { window.location.reload(); });
  window.jasprNext = {
    navigate: function (url) {
      if (window.__jasprNextDart && window.__jasprNextDart.navigate) return window.__jasprNextDart.navigate(url, true);
      navigate(new URL(url, location.href).href, true);
    },
    refresh: function () {
      if (window.__jasprNextDart && window.__jasprNextDart.refresh) return window.__jasprNextDart.refresh();
      return navigate(location.href, false);
    },
    reset: function () {
      if (window.__jasprNextDart && window.__jasprNextDart.reset) return window.__jasprNextDart.reset();
      return navigate(location.href, false);
    },
    invokeAction: function (name, args) {
      if (window.__jasprNextDart && window.__jasprNextDart.invokeAction) return window.__jasprNextDart.invokeAction(name, args || {});
      return postAction(actionEndpoint(name), JSON.stringify(args || {}), 'application/json').then(function (data) {
        if (data && typeof data.redirect === 'string' && data.redirect) navigate(data.redirect, true);
        return data ? data.result : null;
      });
    }
  };
  var style = document.createElement('style');
  style.textContent = 'html.nj-loading::before{content:"";position:fixed;top:0;left:0;width:100%;height:3px;z-index:99999;background:linear-gradient(90deg,#2457d6,#7aa2ff);animation:nj-progress 1s ease-in-out infinite}@keyframes nj-progress{0%{transform:scaleX(0);transform-origin:0 0}50%{transform:scaleX(.7);transform-origin:0 0}100%{transform:scaleX(1);transform-origin:1 0}}';
  document.head.appendChild(style);
})();
''';
