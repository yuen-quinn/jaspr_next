import 'package:blog_example/data/posts.dart';
import 'package:jaspr_next/server.dart';

final route = ApiRouteModule(
  get: (req) async {
    final posts = await getPosts();
    return ApiResponse.json({
      'posts': [for (final post in posts) post.toJson()],
    });
  },
  post: (req) async {
    final body = await req.json();
    final title = body['title'];
    if (title is! String || title.trim().isEmpty) {
      throw const BadRequest('title is required');
    }
    final slug = title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    if (await getPostBySlug(slug) != null) {
      return ApiResponse.json({'error': 'post already exists'}, status: 409);
    }
    final post = await createPost(slug: slug, title: title);
    revalidateTag('posts');
    return ApiResponse.json(post.toJson(), status: 201);
  },
);
