import 'package:jaspr_next/server.dart';
import 'package:jaspr_next/src/pattern.dart';
import 'package:test/test.dart';

void main() {
  group('PathPattern', () {
    test('matches static, dynamic and catch-all segments', () {
      expect(PathPattern('/blog/[slug]').match(['blog', 'hello']), {
        'slug': 'hello',
      });
      expect(PathPattern('/files/[...path]').match(['files', 'a', 'b.txt']), {
        'path': 'a/b.txt',
      });
      expect(PathPattern('/files/[...path]').match(['files']), isNull);
      expect(PathPattern('/:path*').match([]), {'path': ''});
      expect(PathPattern('/:path*').match(['a', 'b']), {'path': 'a/b'});
      expect(
        PathPattern('/old/:id').substitute('/new/:id', {'id': '7'}),
        '/new/7',
      );
      expect(PathPattern('/docs/[[...slug]]').match(['docs']), {});
      expect(PathPattern('/docs/[[...slug]]').match(['docs', 'a', 'b']), {
        'slug': 'a/b',
      });
      expect(PathPattern('/docs/[[...slug]]').build({}), '/docs');
      expect(PathPattern('/docs/[[...slug]]').build({'slug': ''}), '/docs');
      expect(
        PathPattern('/docs/[[...slug]]').build({'slug': 'a/b'}),
        '/docs/a/b',
      );
      expect(PathPattern('/docs/[[...slug]]').isStatic, isFalse);
    });

    test('builds concrete paths and reports static patterns', () {
      expect(PathPattern('/').build({}), '/');
      expect(PathPattern('/about').isStatic, isTrue);
      expect(PathPattern('/blog/[slug]').isStatic, isFalse);
      expect(
        PathPattern('/blog/[slug]').build({'slug': 'hello'}),
        '/blog/hello',
      );
      expect(
        PathPattern('/files/[...path]').build({'path': 'a/b.txt'}),
        '/files/a/b.txt',
      );
      expect(() => PathPattern('/blog/[slug]').build({}), throwsArgumentError);
    });

    test('orders static before dynamic before catch-all', () {
      final patterns = [
        PathPattern('/blog/[[...rest]]'),
        PathPattern('/blog/[...rest]'),
        PathPattern('/blog/[slug]'),
        PathPattern('/blog/new'),
      ]..sort(PathPattern.compareSpecificity);
      expect(patterns.map((pattern) => pattern.source).toList(), [
        '/blog/new',
        '/blog/[slug]',
        '/blog/[...rest]',
        '/blog/[[...rest]]',
      ]);
    });
  });

  group('MemoryCacheStore', () {
    test(
      'revalidatePath invalidates page entries at and below the path',
      () async {
        final store = MemoryCacheStore();
        var calls = 0;
        Future<String> load(String key) => store.getOrCompute(
          key,
          () async => '${++calls}',
          tags: const {'route:/blog'},
        );

        await load('page:/blog');
        await load('page:/blog/hello');
        await load('page:/blog/hello?x=1');
        await load('page:/blogger');
        expect(calls, 4);

        // Cache hits do not recompute.
        await load('page:/blog/hello');
        expect(calls, 4);

        store.invalidatePath('/blog');
        await load('page:/blog');
        await load('page:/blog/hello');
        await load('page:/blog/hello?x=1');
        expect(calls, 7);
        // Unrelated prefix is untouched.
        await load('page:/blogger');
        expect(calls, 7);
      },
    );

    test('revalidateTag invalidates data and tagged routes', () async {
      final store = MemoryCacheStore();
      var calls = 0;
      Future<int> data() => store.getOrCompute(
        'posts',
        () async => ++calls,
        tags: const {'posts'},
      );
      await data();
      await store.getOrCompute(
        'page:/',
        () async => 'x',
        tags: const {'posts'},
      );
      store.invalidateTag('posts');
      await data();
      expect(calls, 2);
    });

    test(
      'evicts least recently used entries when maxEntries is reached',
      () async {
        final store = MemoryCacheStore(maxEntries: 2);
        var calls = 0;
        Future<int> load(String key) =>
            store.getOrCompute(key, () async => ++calls);
        await load('a');
        await load('b');
        await load('a'); // refresh 'a' as most recently used
        expect(calls, 2);
        await load('c'); // evicts 'b'
        expect(calls, 3);
        await load('a');
        expect(calls, 3);
        await load('b');
        expect(calls, 4);
        expect(() => MemoryCacheStore(maxEntries: 0), throwsArgumentError);
      },
    );

    test('prerender tag and path invalidation are timestamp based', () {
      clearPrerenderInvalidations();
      final past = DateTime.now().toUtc().subtract(const Duration(seconds: 1));
      final future = DateTime.now().toUtc().add(const Duration(seconds: 1));
      markPrerenderTagInvalidated('posts');
      markPrerenderPathInvalidated('/blog');
      expect(
        isPrerenderInvalidated('/blog/hello', past, tags: const {}),
        isTrue,
      );
      expect(
        isPrerenderInvalidated('/other', past, tags: const {'posts'}),
        isTrue,
      );
      expect(
        isPrerenderInvalidated('/other', past, tags: const {'other'}),
        isFalse,
      );
      expect(
        isPrerenderInvalidated('/blog/hello', future, tags: const {'posts'}),
        isFalse,
      );
      clearPrerenderInvalidations();
    });

    test('errors are not cached', () async {
      final store = MemoryCacheStore();
      var calls = 0;
      Future<int> fail() => store.getOrCompute('k', () async {
        calls++;
        throw StateError('nope');
      });
      await expectLater(fail(), throwsStateError);
      await expectLater(fail(), throwsStateError);
      expect(calls, 2);
    });
  });

  group('ActionArgs', () {
    test('coerces form strings and json values', () {
      final form = ActionArgs({
        'title': 'Hi',
        'done': 'on',
        'count': '3',
      }, fromForm: true);
      expect(form.requireString('title'), 'Hi');
      expect(form.boolean('done'), isTrue);
      expect(form.requireInt('count'), 3);

      final json = ActionArgs({
        'title': 'Hi',
        'done': true,
        'items': [1, 2],
      });
      expect(json.boolean('done'), isTrue);
      expect(json.requireJson<List<Object?>>('items'), [1, 2]);
    });

    test('throws BadRequest on missing or invalid values', () {
      final args = ActionArgs({'count': 'abc'});
      expect(() => args.requireString('title'), throwsA(isA<BadRequest>()));
      expect(() => args.requireInt('count'), throwsA(isA<BadRequest>()));
    });
  });
}
