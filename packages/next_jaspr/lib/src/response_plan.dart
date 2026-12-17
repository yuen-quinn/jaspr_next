import 'package:shelf/shelf.dart';

import 'context.dart';
import 'renderer.dart';

// Every code path produces a plan; only the server materializes a plan into a
// shelf Response (including headers, cookies and config headers).

sealed class ResponsePlan {
  const ResponsePlan();
}

class RenderedPlan extends ResponsePlan {
  final RenderedContent content;
  final RequestContext? ctx;
  const RenderedPlan(this.content, this.ctx);
}

class RawPlan extends ResponsePlan {
  final Response response;
  final RequestContext? ctx;
  const RawPlan(this.response, this.ctx);
}

class RedirectPlan extends ResponsePlan {
  final int status;
  final String location;
  final RequestContext? ctx;
  const RedirectPlan(this.status, this.location, this.ctx);
}

class PlainPlan extends ResponsePlan {
  final int status;
  final String contentType;
  final String body;
  final RequestContext? ctx;
  const PlainPlan(this.status, this.contentType, this.body, this.ctx);
}

class NavRequest {
  final List<String> clientLayoutKeys;
  final String clientPageKey;
  const NavRequest({required this.clientLayoutKeys, required this.clientPageKey});
}
