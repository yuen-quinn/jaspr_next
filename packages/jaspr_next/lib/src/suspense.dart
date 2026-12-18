import 'dart:async';
import 'dart:typed_data';

import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

/// Collects Suspense boundaries discovered while rendering a document.
class StreamRenderRegistry {
  static final Object zoneKey = Object();

  static StreamRenderRegistry? get current =>
      Zone.current[zoneKey] as StreamRenderRegistry?;

  int _nextId = 0;
  final List<SuspenseTask> tasks = [];

  String register(FutureOr<Component> Function() load) {
    final id = '${_nextId++}';
    tasks.add(SuspenseTask(id, load));
    return id;
  }
}

class SuspenseTask {
  final String id;
  final FutureOr<Component> Function() load;
  const SuspenseTask(this.id, this.load);
}

/// Streams [fallback] first and resolves [child] after the document shell.
///
/// With `JasprNextConfig.streaming = true`, the server emits the shell, then
/// each resolved boundary as an additional HTML chunk with an inline swap
/// script. Without streaming the fallback is rendered.
class Suspense extends StatelessComponent {
  const Suspense({super.key, required this.fallback, required this.child});

  final Component fallback;
  final FutureOr<Component> Function() child;

  @override
  Component build(BuildContext context) {
    final registry = StreamRenderRegistry.current;
    if (registry == null) return fallback;
    final id = registry.register(child);
    return div(
      attributes: {'data-nj-suspense': id, 'style': 'display:contents'},
      [fallback],
    );
  }
}

/// Splits a rendered document before `</body>` so deferred chunks can be
/// streamed before the closing tags.
({Uint8List prefix, Uint8List suffix}) splitDocumentForStreaming(
  Uint8List document,
) {
  const marker = '</body>';
  final needle = marker.codeUnits;
  var index = -1;
  for (var i = document.length - needle.length; i >= 0; i--) {
    var matches = true;
    for (var j = 0; j < needle.length; j++) {
      if (document[i + j] != needle[j]) {
        matches = false;
        break;
      }
    }
    if (matches) {
      index = i;
      break;
    }
  }
  if (index < 0) return (prefix: document, suffix: Uint8List(0));
  return (
    prefix: Uint8List.sublistView(document, 0, index),
    suffix: Uint8List.sublistView(document, index),
  );
}

String suspenseChunk(String id, String html) {
  final needsHydration = html.contains('<!--@') || html.contains('<!--/@');
  return '<div data-nj-suspense-content="$id"'
      '${needsHydration ? ' data-nj-hydrate="1"' : ''} style="display:contents">'
      '$html</div>'
      '<script>(function(){var s=document.querySelector(\'[data-nj-suspense="$id"]\');'
      'var d=document.querySelector(\'[data-nj-suspense-content="$id"]\');'
      'if(!s||!d)return;var f=document.createDocumentFragment();'
      'while(d.firstChild){f.appendChild(d.firstChild);}s.replaceWith(f);'
      '${needsHydration ? "document.dispatchEvent(new CustomEvent('jasprnext:hydrate'));" : ''}'
      '})();</script>';
}
