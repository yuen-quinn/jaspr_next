import 'package:jaspr_next/server.dart';

final loading = LoadingModule(
  () => div(classes: 'loading', [
    p([Component.text('Loading blog…')]),
  ]),
);
