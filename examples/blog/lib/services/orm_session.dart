import 'package:blog_example/db.dart';
import 'package:jaspr_next_orm/jaspr_next_orm.dart';

/// Returns the active ORM session, falling back to the app-wide session.
OrmSession ormSession() {
  try {
    return OrmSession.current;
  } on OrmNotInitializedError {
    return orm.session;
  }
}
