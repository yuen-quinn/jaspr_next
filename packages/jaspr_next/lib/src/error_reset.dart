import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

/// Button that asks the client runtime to retry the current segment after an
/// error boundary is shown (Next.js `reset()` equivalent).
Component errorResetButton({
  String label = 'Try again',
  String? classes,
  Map<String, String> attributes = const {},
}) => button(
  classes: classes,
  attributes: {'type': 'button', 'data-nj-error-reset': '', ...attributes},
  [Component.text(label)],
);
