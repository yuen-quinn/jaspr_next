import 'package:jaspr/jaspr.dart';

Component buildServerDynamic(
  Future<Component> Function() loader,
  Component fallback,
) => fallback;
