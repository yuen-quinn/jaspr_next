import 'package:blog_example/.jaspr_next/route_paths.g.dart';
import 'package:jaspr_next/server.dart';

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
              href: ctx.localizedPath(RoutePaths.home),
              [Component.text(ctx.t('nav.home'))],
            ),
            div(classes: 'flex items-center gap-4 text-sm', [
              a(
                classes: 'text-blue-700 hover:underline',
                href: ctx.localizedPath(RoutePaths.blog),
                [Component.text(ctx.t('nav.blog'))],
              ),
              a(
                classes: 'text-blue-700 hover:underline',
                href: ctx.localizedPath(RoutePaths.about),
                [Component.text(ctx.t('nav.about'))],
              ),
              a(
                classes: 'text-blue-700 hover:underline',
                href: ctx.localizedPath(RoutePaths.todos),
                [Component.text(ctx.t('nav.todos'))],
              ),
              a(
                classes: 'text-blue-700 hover:underline',
                href: ctx.localeSwitchUrl(ctx.locale == 'en' ? 'zh' : 'en'),
                [Component.text(ctx.t('nav.switchLanguage'))],
              ),
            ]),
          ],
        ),
      ]),
      main_(classes: 'mx-auto max-w-3xl px-5 py-8', [child]),
      footer(classes: 'mx-auto max-w-3xl px-5 pb-10 text-sm text-slate-500', [
        p([Component.text(ctx.t('footer'))]),
      ]),
    ]),
  ]),
);
