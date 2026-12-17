import 'package:jaspr_next_orm/jaspr_next.dart';

import '../.jaspr_next/routes.g.dart';
import '../app/db.dart';
import '../jaspr_next.config.dart';

Future<void> main() async {
  await orm.serveWithOrm(config: config, manifest: buildManifest());
}
