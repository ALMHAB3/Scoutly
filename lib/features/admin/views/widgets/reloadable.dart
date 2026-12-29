import 'package:flutter/widgets.dart';

/// A tab whose page can ask it to read its data again.
mixin Reloadable<T extends StatefulWidget> on State<T> {
  Future<void> reload();
}
