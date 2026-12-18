import 'dart:typed_data';

import 'package:jaspr/dom.dart' show script;
import 'package:jaspr/jaspr.dart' show Component;
import 'package:jaspr/server.dart' as jaspr;
import 'package:shelf/shelf.dart';

/// The output of rendering one document segment, independent of HTTP plumbing.
class RenderedContent {
  final int status;
  final Uint8List body;
  final Map<String, String> responseHeaders;
  final List<String> setCookies;

  const RenderedContent({
    required this.status,
    required this.body,
    this.responseHeaders = const {},
    this.setCookies = const [],
  });
}

/// Isolates direct Jaspr server rendering APIs behind one adapter.
class JasprRenderer {
  /// Creates a renderer, initializing Jaspr with [options] when provided.
  ///
  /// Passing the generated `defaultServerOptions` registers `@client`
  /// components and injects the client entrypoint script into documents.
  JasprRenderer({jaspr.ServerOptions? options}) {
    if (!jaspr.Jaspr.isInitialized || options != null) {
      jaspr.Jaspr.initializeApp(
        options: options ?? const jaspr.ServerOptions(),
      );
    }
  }

  /// Renders a full HTML document.
  Future<RenderedContent> renderDocument({
    String? title,
    String? lang,
    String? dir,
    Map<String, String> meta = const {},
    List<Component> head = const [],
    required Component body,
    required Request request,
    required int status,
    Map<String, String> responseHeaders = const {},
    List<String> setCookies = const [],
    bool includeClientRuntime = true,
  }) async {
    final rendered = await jaspr.renderComponent(
      jaspr.Document(
        title: title,
        lang: lang,
        meta: meta,
        head: [
          ...head,
          if (includeClientRuntime)
            const script(src: '/_nj/client.js', defer: true),
        ],
        body: dir == null
            ? body
            : Component.fragment([
                jaspr.Document.html(attributes: {'dir': dir}),
                body,
              ]),
      ),
      request: request,
    );
    return RenderedContent(
      status: status,
      body: rendered.body,
      responseHeaders: responseHeaders,
      setCookies: setCookies,
    );
  }

  /// Renders a bare HTML fragment (no `<html>`/`<head>`/`<body>` wrapper).
  Future<Uint8List> renderFragment(Component body, Request request) async =>
      (await jaspr.renderComponent(
        body,
        request: request,
        standalone: true,
      )).body;
}
