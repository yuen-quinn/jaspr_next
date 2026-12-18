import 'dart:convert';
import 'dart:io';

import 'package:jaspr_next/server.dart';
import 'package:test/test.dart';

const _noWeb = '/nonexistent-next-jaspr-web';
const _noPrerender = '/nonexistent-next-jaspr-prerender';

I18nConfig _i18n({
  LocalePrefix prefix = LocalePrefix.asNeeded,
  bool detection = true,
  Map<String, Map<String, Object?>>? messages,
}) => I18nConfig(
  locales: const ['en', 'zh'],
  defaultLocale: 'en',
  localePrefix: prefix,
  localeDetection: detection,
  messages:
      messages ??
      const {
        'en': {
          'nav': {'home': 'Home', 'about': 'About'},
          'greeting': 'Hello, {name}!',
          'fallbackOnly': 'English fallback',
          'notFound': 'Not found',
          'api': 'Hello from API',
        },
        'zh': {
          'nav': {'home': '首页', 'about': '关于'},
          'greeting': '你好，{name}！',
          'notFound': '未找到',
          'api': '来自 API 的问候',
        },
      },
);

class _Res {
  _Res(this.statusCode, this.headers, this.bodyText);

  final int statusCode;
  final Map<String, List<String>> headers;
  final String bodyText;

  String? header(String name) {
    final values = headers[name.toLowerCase()];
    return values == null || values.isEmpty ? null : values.first;
  }

  Map<String, dynamic> json() => jsonDecode(bodyText) as Map<String, dynamic>;
}

Future<_Res> _send(
  Handler handler,
  String method,
  String path, {
  Map<String, String> headers = const {},
  Object? body,
}) async {
  final response = await handler(
    Request(
      method,
      Uri.parse('http://localhost$path'),
      headers: headers,
      body: body,
    ),
  );
  return _Res(
    response.statusCode,
    response.headersAll,
    await response.readAsString(),
  );
}

RouteManifest _manifest({List<PageRouteDef>? pages}) => RouteManifest(
  pages:
      pages ??
      [
        PageRouteDef(
          path: '/',
          page: PageModule(
            load: (ctx) => div([
              h1([Component.text(ctx.t('nav.home'))]),
              p([Component.text('locale=${ctx.locale}')]),
            ]),
          ),
        ),
        PageRouteDef(
          path: '/about',
          page: PageModule(
            cache: const RouteCache(tags: {'about'}),
            load: (ctx) async {
              ctx.meta.title = ctx.t('nav.about');
              return div([
                h1([Component.text(ctx.t('nav.about'))]),
                p([
                  Component.text(ctx.t('greeting', {'name': 'Alex'})),
                ]),
                p([Component.text(ctx.t('fallbackOnly'))]),
                p([Component.text(ctx.t('missing.key'))]),
                p([Component.text('locale=${ctx.locale}')]),
                p([Component.text('href=${ctx.localizedPath('/about')}')]),
                p([
                  Component.text(
                    'switch=${ctx.localeSwitchUrl(ctx.locale == 'en' ? 'zh' : 'en')}',
                  ),
                ]),
              ]);
            },
          ),
        ),
        PageRouteDef(
          path: '/blog/[slug]',
          page: PageModule(
            load: (ctx) => div([
              h1([Component.text('post ${ctx.params['slug']} ${ctx.locale}')]),
            ]),
          ),
        ),
      ],
  apis: [
    ApiRouteDef(
      path: '/api/hello',
      module: ApiRouteModule(
        get: (req) async =>
            ApiResponse.json({'locale': req.locale, 'message': req.t('api')}),
      ),
    ),
  ],
  globalNotFound: NotFoundModule(
    (ctx) => div([
      h1([Component.text(ctx.t('notFound'))]),
    ]),
  ),
);

Handler _handler({
  I18nConfig? i18n,
  RouteManifest? manifest,
  bool enablePrerender = false,
  String prerenderDir = _noPrerender,
}) => createJasprNextHandler(
  config: JasprNextConfig(
    appDir: 'app',
    webDir: _noWeb,
    prerenderDir: prerenderDir,
    i18n: i18n ?? _i18n(),
  ),
  manifest: manifest ?? _manifest(),
  enablePrerender: enablePrerender,
);

void main() {
  setUp(() {
    resetCacheStore();
    clearPrerenderInvalidations();
  });

  group('I18nRuntime', () {
    test('flattens nested catalogs and interpolates/falls back', () {
      final runtime = I18nRuntime(_i18n());
      final zh = runtime.translationsFor('zh');
      expect(zh.t('nav.home'), '首页');
      expect(zh.t('greeting', {'name': '小明'}), '你好，小明！');
      expect(zh.t('fallbackOnly'), 'English fallback');
      expect(zh.t('missing.key'), 'missing.key');
    });

    test('parses Accept-Language with q values', () {
      final runtime = I18nRuntime(_i18n());
      expect(runtime.localeFromAcceptLanguage('zh-CN,zh;q=0.9,en;q=0.8'), 'zh');
      expect(runtime.localeFromAcceptLanguage('fr;q=1, en;q=0.5'), 'en');
      expect(runtime.localeFromAcceptLanguage('zh;q=0.1, en;q=0.9'), 'en');
      expect(runtime.localeFromAcceptLanguage('fr'), isNull);
    });

    test('localizes and strips paths', () {
      final runtime = I18nRuntime(_i18n());
      expect(runtime.localizePath('/about', 'en'), '/about');
      expect(runtime.localizePath('/about', 'zh'), '/zh/about');
      expect(runtime.localizePath('/', 'zh'), '/zh');
      expect(runtime.localizePath('/zh/about?x=1', 'zh'), '/zh/about?x=1');
      expect(runtime.stripLocaleFromPath('/zh/about'), '/about');
      expect(runtime.stripLocaleFromPath('/about'), '/about');

      final always = I18nRuntime(_i18n(prefix: LocalePrefix.always));
      expect(always.localizePath('/about', 'en'), '/en/about');
      final never = I18nRuntime(_i18n(prefix: LocalePrefix.never));
      expect(never.localizePath('/about', 'zh'), '/about');
    });

    test('normalizes localized paths for invalidation', () {
      I18nRuntime(_i18n());
      expect(normalizeI18nPath('/zh/about'), '/about');
      expect(normalizeI18nPath('/en/about?x=1'), '/about?x=1');
      expect(normalizeI18nPath('/about'), '/about');
    });

    test('validates config', () {
      expect(
        () => I18nConfig(locales: const [], defaultLocale: 'en').validate(),
        throwsArgumentError,
      );
      expect(
        () => I18nConfig(locales: const ['en'], defaultLocale: 'zh').validate(),
        throwsArgumentError,
      );
    });
  });

  group('locale routing', () {
    test(
      'asNeeded serves default unprefixed and prefixed other locales',
      () async {
        final handler = _handler();
        final en = await _send(handler, 'GET', '/about');
        expect(en.statusCode, 200);
        expect(en.bodyText, contains('About'));
        expect(en.bodyText, contains('Hello, Alex!'));
        expect(en.bodyText, contains('English fallback'));
        expect(en.bodyText, contains('href=/about'));
        expect(en.bodyText, contains('switch=/_nj/locale/zh?next=%2Fabout'));
        expect(en.bodyText, contains('<html lang="en"'));

        final zh = await _send(handler, 'GET', '/zh/about');
        expect(zh.statusCode, 200);
        expect(zh.bodyText, contains('关于'));
        expect(zh.bodyText, contains('你好，Alex！'));
        expect(zh.bodyText, contains('href=/zh/about'));
        expect(zh.bodyText, contains('switch=/_nj/locale/en?next=%2Fabout'));
        expect(zh.bodyText, contains('<html lang="zh"'));
        expect(zh.bodyText, contains('locale=zh'));
        expect(zh.header('set-cookie'), contains('NJ_LOCALE=zh'));
      },
    );

    test(
      'asNeeded switch link updates the cookie and switches back to default',
      () async {
        final handler = _handler();
        final switchToZh = await _send(
          handler,
          'GET',
          '/_nj/locale/zh?next=/about',
        );
        expect(switchToZh.statusCode, 303);
        expect(switchToZh.header('location'), '/zh/about');
        expect(switchToZh.header('set-cookie'), contains('NJ_LOCALE=zh'));

        final zh = await _send(
          handler,
          'GET',
          '/zh/about',
          headers: {'cookie': 'NJ_LOCALE=zh'},
        );
        expect(zh.bodyText, contains('switch=/_nj/locale/en?next=%2Fabout'));

        final switchToEn = await _send(
          handler,
          'GET',
          '/_nj/locale/en?next=/about',
          headers: {'cookie': 'NJ_LOCALE=zh'},
        );
        expect(switchToEn.statusCode, 303);
        expect(switchToEn.header('location'), '/about');
        expect(switchToEn.header('set-cookie'), contains('NJ_LOCALE=en'));

        final en = await _send(
          handler,
          'GET',
          '/about',
          headers: {'cookie': 'NJ_LOCALE=en'},
        );
        expect(en.statusCode, 200);
        expect(en.bodyText, contains('About'));
        expect(en.bodyText, isNot(contains('关于')));
      },
    );

    test('default locale prefix redirects away in asNeeded', () async {
      final handler = _handler();
      final response = await _send(handler, 'GET', '/en/about?x=1');
      expect(response.statusCode, 308);
      expect(response.header('location'), '/about?x=1');
    });

    test('detects locale from cookie and Accept-Language', () async {
      final handler = _handler();
      final cookie = await _send(
        handler,
        'GET',
        '/about?x=1',
        headers: {'cookie': 'NJ_LOCALE=zh'},
      );
      expect(cookie.statusCode, 308);
      expect(cookie.header('location'), '/zh/about?x=1');
      expect(cookie.header('vary'), contains('Accept-Language'));

      final header = await _send(
        handler,
        'GET',
        '/about',
        headers: {'accept-language': 'zh-CN,zh;q=0.9,en;q=0.8'},
      );
      expect(header.statusCode, 308);
      expect(header.header('location'), '/zh/about');
    });

    test('localeDetection false keeps unprefixed default', () async {
      final handler = _handler(i18n: _i18n(detection: false));
      final response = await _send(
        handler,
        'GET',
        '/about',
        headers: {'accept-language': 'zh'},
      );
      expect(response.statusCode, 200);
      expect(response.bodyText, contains('About'));
    });

    test(
      'always prefixes every locale and redirects unprefixed pages',
      () async {
        final handler = _handler(i18n: _i18n(prefix: LocalePrefix.always));
        final root = await _send(handler, 'GET', '/');
        expect(root.statusCode, 308);
        expect(root.header('location'), '/en');

        final en = await _send(handler, 'GET', '/en/about');
        expect(en.statusCode, 200);
        expect(en.bodyText, contains('About'));
        final zh = await _send(handler, 'GET', '/zh/about');
        expect(zh.statusCode, 200);
        expect(zh.bodyText, contains('关于'));
      },
    );

    test(
      'never mode resolves locale from cookie and switches via endpoint',
      () async {
        final handler = _handler(i18n: _i18n(prefix: LocalePrefix.never));
        final zh = await _send(
          handler,
          'GET',
          '/about',
          headers: {'cookie': 'NJ_LOCALE=zh'},
        );
        expect(zh.statusCode, 200);
        expect(zh.bodyText, contains('关于'));
        expect(zh.bodyText, contains('switch=/_nj/locale/en?next=%2Fabout'));

        final switchResponse = await _send(
          handler,
          'GET',
          '/_nj/locale/zh?next=/about',
        );
        expect(switchResponse.statusCode, 303);
        expect(switchResponse.header('location'), '/about');
        expect(switchResponse.header('set-cookie'), contains('NJ_LOCALE=zh'));

        final prefixed = await _send(handler, 'GET', '/zh/about');
        expect(prefixed.statusCode, 308);
        expect(prefixed.header('location'), '/about');
      },
    );

    test('API routes are not localized and expose locale/t', () async {
      final handler = _handler();
      final en = await _send(handler, 'GET', '/api/hello');
      expect(en.statusCode, 200);
      expect(en.json(), {'locale': 'en', 'message': 'Hello from API'});

      final zh = await _send(
        handler,
        'GET',
        '/api/hello',
        headers: {'cookie': 'NJ_LOCALE=zh'},
      );
      expect(zh.json(), {'locale': 'zh', 'message': '来自 API 的问候'});

      final prefixed = await _send(handler, 'GET', '/zh/api/hello');
      expect(prefixed.statusCode, 404);
    });

    test('not found pages are localized', () async {
      final handler = _handler();
      final zh = await _send(handler, 'GET', '/zh/missing');
      expect(zh.statusCode, 404);
      expect(zh.bodyText, contains('未找到'));
      expect(zh.bodyText, contains('<html lang="zh"'));
    });

    test(
      'route cache isolates locales and revalidatePath clears all',
      () async {
        final handler = _handler();
        final en = await _send(handler, 'GET', '/about');
        final zh = await _send(handler, 'GET', '/zh/about');
        expect(en.bodyText, contains('About'));
        expect(zh.bodyText, contains('关于'));

        final againEn = await _send(handler, 'GET', '/about');
        expect(againEn.bodyText, contains('About'));
        expect(againEn.bodyText, isNot(contains('关于')));

        revalidatePath('/about');
        final afterZh = await _send(handler, 'GET', '/zh/about');
        expect(afterZh.bodyText, contains('关于'));
      },
    );

    test('soft navigation returns localized fragment and lang/dir', () async {
      final handler = _handler();
      final response = await _send(
        handler,
        'GET',
        '/zh/about',
        headers: {
          'x-jasprnext-nav': '1',
          'x-jasprnext-segments': Uri.encodeComponent(
            jsonEncode(['layout:', 'page:about']),
          ),
        },
      );
      expect(response.statusCode, 200);
      final data = response.json();
      expect(data['locale'], 'zh');
      expect(data['lang'], 'zh');
      expect(data['dir'], 'ltr');
      expect(data['html'], contains('关于'));
    });

    test('RTL locales set dir attribute', () async {
      final i18n = I18nConfig(
        locales: const ['en', 'ar'],
        defaultLocale: 'en',
        messages: const {
          'en': {
            'nav': {'home': 'Home'},
          },
          'ar': {
            'nav': {'home': 'الصفحة الرئيسية'},
          },
        },
      );
      final handler = _handler(i18n: i18n);
      final ar = await _send(handler, 'GET', '/ar');
      expect(ar.statusCode, 200);
      expect(ar.bodyText, contains('<html lang="ar" dir="rtl"'));
    });

    test('config redirects localize targets', () async {
      final handler = createJasprNextHandler(
        config: JasprNextConfig(
          appDir: 'app',
          webDir: _noWeb,
          prerenderDir: _noPrerender,
          i18n: _i18n(),
          redirects: const [
            RedirectRule(from: '/old', to: '/about', permanent: true),
          ],
        ),
        manifest: _manifest(),
      );
      final response = await _send(
        handler,
        'GET',
        '/zh/old',
        headers: {'cookie': 'NJ_LOCALE=zh'},
      );
      expect(response.statusCode, 301);
      expect(response.header('location'), '/zh/about');
    });

    test('actions resolve locale from referer and translate', () async {
      final action = ServerAction('localeAction', (ctx, args) async {
        return {
          'locale': ctx.locale,
          'message': ctx.t('greeting', {'name': 'Fan'}),
        };
      });
      final handler = _handler(
        manifest: RouteManifest(pages: _manifest().pages, actions: [action]),
      );
      final response = await _send(
        handler,
        'POST',
        '/_nj/action/localeAction',
        headers: {
          'content-type': 'application/json',
          'x-nj-action': '1',
          'referer': 'http://localhost/zh/about',
        },
        body: '{}',
      );
      expect(response.statusCode, 200);
      expect(response.json()['result'], {'locale': 'zh', 'message': '你好，Fan！'});
    });

    test(
      'prerenders every locale and invalidates all locale variants',
      () async {
        final dir = Directory.systemTemp.createTempSync('nj_i18n_prerender_');
        addTearDown(() {
          if (dir.existsSync()) dir.deleteSync(recursive: true);
        });
        final manifest = _manifest(
          pages: [
            PageRouteDef(
              path: '/about',
              page: PageModule(
                prerender: const PrerenderConfig(tags: {'about'}),
                load: (ctx) => div([Component.text(ctx.t('nav.about'))]),
              ),
            ),
          ],
        );
        final config = JasprNextConfig(
          appDir: 'app',
          webDir: _noWeb,
          prerenderDir: dir.path,
          i18n: _i18n(),
        );
        final count = await prerenderApp(
          config: config,
          manifest: manifest,
          outputDir: dir.path,
        );
        expect(count, 2);
        expect(File('${dir.path}/about.html').existsSync(), isTrue);
        expect(File('${dir.path}/zh/about.html').existsSync(), isTrue);
        final raw = jsonDecode(
          File('${dir.path}/_manifest.json').readAsStringSync(),
        ) as Map<String, dynamic>;
        final entries = raw['entries'] as List;
        expect(entries.map((e) => (e as Map)['locale']).toSet(), {'en', 'zh'});

        final handler = _handler(
          manifest: manifest,
          enablePrerender: true,
          prerenderDir: dir.path,
        );
        final en = await _send(handler, 'GET', '/about');
        expect(en.header('x-jasprnext-prerender'), 'HIT');
        expect(en.bodyText, contains('About'));
        final zh = await _send(handler, 'GET', '/zh/about');
        expect(zh.header('x-jasprnext-prerender'), 'HIT');
        expect(zh.bodyText, contains('关于'));

        markPrerenderPathInvalidated('/about');
        final stale = await _send(handler, 'GET', '/zh/about');
        expect(stale.header('x-jasprnext-prerender'), 'STALE');
        await Future<void>.delayed(const Duration(milliseconds: 100));
      },
    );
  });
}
