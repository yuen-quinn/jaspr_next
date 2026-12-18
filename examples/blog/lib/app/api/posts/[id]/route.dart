import 'package:blog_example/data/posts.dart';
import 'package:jaspr_next/server.dart';

final route = ApiRouteModule(
  get: (req) async {
    final post = await getPostById(req.params['id']!);
    if (post == null) {
      return ApiResponse.json({'error': 'not found'}, status: 404);
    }
    return ApiResponse.json(post.toJson());
  },
  patch: (req) async {
    final body = await req.json();
    final post = await updatePost(req.params['id']!, body);
    if (post == null) {
      return ApiResponse.json({'error': 'not found'}, status: 404);
    }
    revalidateTag('posts');
    return ApiResponse.json(post.toJson());
  },
);
