import 'package:blog_example/models/post.dart';
import 'package:blog_example/services/orm_session.dart';
import 'package:jaspr_next_orm/jaspr_next_orm.dart';

/// Database-backed repository for blog posts.
class PostRepo {
  const PostRepo();

  /// Kept for compatibility with older examples; rows live in PostgreSQL.
  const PostRepo.seeded();

  Future<List<Post>> latest() => Posts.all()
      .orderBy((p) => p.createdAt.desc())
      .toList(session: ormSession());

  Future<Post?> bySlug(String slug) => Posts.where(
    (p) => p.slug.eq(slug),
  ).firstOrNull(session: ormSession());

  Future<Post?> byId(String id) => bySlug(id);

  Future<Post> create({
    required String slug,
    required String title,
    String summary = '',
    String body = '',
  }) => Posts.insert(
    PostInsert(slug: slug, title: title, summary: summary, body: body),
    session: ormSession(),
  );

  Future<Post?> update(String slug, Map<String, dynamic> values) async {
    final existing = await bySlug(slug);
    if (existing == null) return null;
    final session = ormSession();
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
    final session = ormSession();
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
