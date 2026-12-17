import 'package:blog_example/db.dart';
import 'package:next_jaspr_orm/next_jaspr.dart';

import '../.next_jaspr/routes.g.dart';
import '../next_jaspr.config.dart';

Future<void> main() async {
  await orm.serveWithOrm(config: config, manifest: buildManifest());
}
