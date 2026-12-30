import 'dart:async';

import 'package:intl/date_symbol_data_local.dart';

/// Runs before every test file. The app loads date formats at startup (main.dart); screens on TV
/// now show the clock in their top bar, which needs them, so tests load them the same way.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  await initializeDateFormatting();
  await testMain();
}
