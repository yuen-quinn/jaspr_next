import 'package:blog_example/db.dart';
import 'package:blog_example/models/post.dart';
import 'package:jaspr_next_orm/jaspr_next_orm.dart';

/// Returns all posts, newest first.
Future<List<Post>> getPosts() => Posts.all()
    .orderBy((post) => post.createdAt.desc())
    .toList(session: ormSession());

/// Returns the post with [slug], or `null` when it does not exist.
Future<Post?> getPostBySlug(String slug) =>
    Posts.where((post) => post.slug.eq(slug))
        .firstOrNull(session: ormSession());

/// Returns the post with [id] (the example uses the slug as its id).
Future<Post?> getPostById(String id) => getPostBySlug(id);

/// Inserts a post and returns the stored row.
Future<Post> createPost({
  required String slug,
  required String title,
  String summary = '',
  String body = '',
}) => Posts.insert(
  PostInsert(slug: slug, title: title, summary: summary, body: body),
  session: ormSession(),
);

/// Applies the provided fields to the post with [slug].
Future<Post?> updatePost(String slug, Map<String, dynamic> values) async {
  final existing = await getPostBySlug(slug);
  if (existing == null) return null;
  final session = ormSession();
  await Posts.where((post) => post.slug.eq(slug)).update(
    PostPatch(
      title: Optional.set(values['title'] as String? ?? existing.title),
      summary: Optional.set(values['summary'] as String? ?? existing.summary),
      body: Optional.set(values['body'] as String? ?? existing.body),
    ),
    session: session,
  );
  return Posts.where((post) => post.slug.eq(slug))
      .firstOrNull(session: session);
}
