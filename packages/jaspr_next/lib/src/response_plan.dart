import 'dart:async';

import 'package:shelf/shelf.dart';

import 'context.dart';
import 'renderer.dart';

// Every code path produces a plan; only the server materializes a plan into a
// shelf Response (including headers, cookies and config headers).

sealed class ResponsePlan {
  const ResponsePlan();

  RequestContext? get ctx;
}

class RenderedPlan extends ResponsePlan {
  final RenderedContent content;
  @override
  final RequestContext? ctx;
  const RenderedPlan(this.content, this.ctx);
}

class StreamedPlan extends ResponsePlan {
  final int status;
  final Stream<List<int>> body;
  final Map<String, String> responseHeaders;
  final List<String> setCookies;
  @override
  final RequestContext? ctx;

  const StreamedPlan(
    this.status,
    this.body, {
    this.responseHeaders = const {},
    this.setCookies = const [],
    this.ctx,
  });
}

class RawPlan extends ResponsePlan {
  final Response response;
  @override
  final RequestContext? ctx;
  const RawPlan(this.response, this.ctx);
}

class RedirectPlan extends ResponsePlan {
  final int status;
  final String location;
  @override
  final RequestContext? ctx;
  const RedirectPlan(this.status, this.location, this.ctx);
}

class PlainPlan extends ResponsePlan {
  final int status;
  final String contentType;
  final String body;
  @override
  final RequestContext? ctx;
  const PlainPlan(this.status, this.contentType, this.body, this.ctx);
}

class NavRequest {
  final List<String> clientLayoutKeys;
  final String clientPageKey;
  const NavRequest({
    required this.clientLayoutKeys,
    required this.clientPageKey,
  });
}
