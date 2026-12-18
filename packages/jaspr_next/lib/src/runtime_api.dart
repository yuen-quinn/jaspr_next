import 'dart:async';

import 'package:jaspr_next_middleware/jaspr_next_middleware.dart';

import 'context.dart';

RequestContext _requireContext(String name) {
  final context = RequestContext.current;
  if (context == null) {
    throw StateError('$name() is only available during a jaspr_next request.');
  }
  return context;
}

/// Read cookies for the current request (Next.js `cookies()`).
RequestCookies cookies() {
  final context = _requireContext('cookies');
  context.dynamicApiUsed = true;
  return context.cookies;
}

/// Read request headers for the current request (Next.js `headers()`).
NextHeaders headers() {
  final context = _requireContext('headers');
  context.dynamicApiUsed = true;
  return context.headers;
}

/// Draft mode state for the current request.
class DraftMode {
  DraftMode(this._context);

  final RequestContext _context;

  bool get isEnabled =>
      _context.cookies.get('__jaspr_next_draft')?.value == '1';

  void enable() => _context.setCookie(
    '__jaspr_next_draft',
    '1',
    path: '/',
    httpOnly: true,
    sameSite: 'lax',
  );

  void disable() => _context.setCookie(
    '__jaspr_next_draft',
    '',
    path: '/',
    httpOnly: true,
    maxAge: 0,
    sameSite: 'lax',
  );
}

/// Draft mode controls (Next.js `draftMode()`).
DraftMode draftMode() {
  final context = _requireContext('draftMode');
  context.dynamicApiUsed = true;
  return DraftMode(context);
}

/// Schedules [callback] after the response is produced (Next.js `after()`).
void after(FutureOr<void> Function() callback) {
  _requireContext('after').after(callback);
}
