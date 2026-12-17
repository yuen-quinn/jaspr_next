import 'package:blog_example/db.dart';
import 'package:blog_example/models/post.dart';
import 'package:blog_example/models/todo.dart';
import 'package:jaspr_next_orm/jaspr_next_orm.dart';

OrmSession _session() {
  try {
    return OrmSession.current;
  } on OrmNotInitializedError {
    return orm.session;
  }
}

/// Database-backed repository for blog posts.
class PostRepo {
  const PostRepo();

  /// Kept for compatibility with older examples; rows live in PostgreSQL.
  const PostRepo.seeded();

  Future<List<Post>> latest() => Posts.all()
      .orderBy((p) => p.createdAt.desc())
      .toList(session: _session());

  Future<Post?> bySlug(String slug) => Posts.where(
    (p) => p.slug.eq(slug),
  ).firstOrNull(session: _session());

  Future<Post?> byId(String id) => bySlug(id);

  Future<Post> create({
    required String slug,
    required String title,
    String summary = '',
    String body = '',
  }) => Posts.insert(
    PostInsert(slug: slug, title: title, summary: summary, body: body),
    session: _session(),
  );

  Future<Post?> update(String slug, Map<String, dynamic> values) async {
    final existing = await bySlug(slug);
    if (existing == null) return null;
    final session = _session();
    await Posts.where((p) => p.slug.eq(slug)).update(
      PostPatch(
        title: Optional.set(values['title'] as String? ?? existing.title),
        summary: Optional.set(values['summary'] as String? ?? existing.summary),
        body: Optional.set(values['body'] as String? ?? existing.body),
      ),
      session: session,
    );
    return Posts.where(
      (p) => p.slug.eq(slug),
    ).firstOrNull(session: session);
  }

  /// Inserts the example posts when the table is empty.
  Future<void> seedDefaults() async {
    final session = _session();
    if (await Posts.all().count(session: session) > 0) return;
    await Posts.insertAll([
      const PostInsert(
        slug: 'hello',
        title: 'Hello jaspr_next',
        summary: 'A tiny Next.js-style framework for Jaspr.',
        body:
            'Routes are files. Pages are Jaspr components. Data loads on the server.',
      ),
      const PostInsert(
        slug: 'actions',
        title: 'Server actions',
        summary: 'Progressive forms that work without JavaScript.',
        body: 'POST an HTML form to the action endpoint and get a 303 back.',
      ),
    ], session: session);
  }
}

/// Database-backed repository for todos created by server actions.
class TodoRepo {
  const TodoRepo();

  Future<List<Todo>> all() => Todos.all()
      .orderBy((t) => t.createdAt.asc())
      .toList(session: _session());

  Future<Todo> add(String title, bool done) => Todos.insert(
    TodoInsert(title: title, done: done),
    session: _session(),
  );

  Future<int> clear() =>
      Todos.all().allowAllRows().delete(session: _session());
}
