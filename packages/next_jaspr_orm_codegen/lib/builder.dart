import 'package:build/build.dart';
import 'package:source_gen/source_gen.dart';

import 'generator.dart';

/// Build runner factory for the `nj_orm` shared part builder.
Builder ormBuilder(BuilderOptions options) =>
    SharedPartBuilder([OrmGenerator()], 'nj_orm');
