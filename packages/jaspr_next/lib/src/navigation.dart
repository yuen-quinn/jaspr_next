import 'exceptions.dart';

/// Redirects a page, layout, route handler or action (Next.js `redirect`).
Never redirect(String url, {int status = 307}) =>
    throw Redirect(url, status: status);

/// Permanent redirect (Next.js `permanentRedirect`).
Never permanentRedirect(String url) => throw Redirect(url, status: 308);

/// Renders the nearest not-found boundary (Next.js `notFound`).
Never notFound([String message = 'Not Found']) => throw NotFound(message);
