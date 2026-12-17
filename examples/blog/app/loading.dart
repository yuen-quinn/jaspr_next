import 'package:next_jaspr/server.dart';

final loading = LoadingModule(
  () => div(classes: 'loading', [
    p([Component.text('Loading page…')]),
  ]),
);
