import 'package:jaspr_next/server.dart';

import '../.jaspr_next/route_paths.g.dart';

final layout = LayoutModule(
  render: (ctx, child, _) => Component.fragment([
    Document.head(
      children: [link(rel: 'stylesheet', href: '/styles.css')],
    ),
    div(classes: 'min-h-screen bg-slate-50 text-slate-800', [
      header(classes: 'border-b border-slate-200 bg-white', [
        nav(
          classes:
              'mx-auto flex max-w-3xl flex-wrap items-center gap-4 px-5 py-4',
          [
            a(
              classes: 'font-semibold text-slate-900 hover:text-blue-700',
              href: RoutePaths.home,
              [Component.text('jaspr_next')],
            ),
            div(classes: 'flex items-center gap-4 text-sm', [
              a(
                classes: 'text-blue-700 hover:underline',
                href: RoutePaths.blog,
                [Component.text('Blog')],
              ),
              a(
                classes: 'text-blue-700 hover:underline',
                href: RoutePaths.about,
                [Component.text('About')],
              ),
              a(
                classes: 'text-blue-700 hover:underline',
                href: RoutePaths.todos,
                [Component.text('Todos')],
              ),
            ]),
          ],
        ),
      ]),
      main_(classes: 'mx-auto max-w-3xl px-5 py-8', [child]),
      footer(classes: 'mx-auto max-w-3xl px-5 pb-10 text-sm text-slate-500', [
        p([Component.text('Built with jaspr_next + Jaspr')]),
      ]),
    ]),
  ]),
);
