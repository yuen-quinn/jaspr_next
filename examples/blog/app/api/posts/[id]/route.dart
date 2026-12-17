import 'package:blog_example/data.dart';
import 'package:next_jaspr/server.dart';

final route = ApiRouteModule(
  get: (req) async {
    final post = await req.get<PostRepo>().byId(req.params['id']!);
    if (post == null) {
      return ApiResponse.json({'error': 'not found'}, status: 404);
    }
    return ApiResponse.json(post.toJson());
  },
  patch: (req) async {
    final body = await req.json();
    final post = await req.get<PostRepo>().update(req.params['id']!, body);
    if (post == null) {
      return ApiResponse.json({'error': 'not found'}, status: 404);
    }
    revalidateTag('posts');
    return ApiResponse.json(post.toJson());
  },
);
