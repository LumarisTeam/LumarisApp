import 'dart:io';

import 'runner.dart';

Future<void> main(List<String> arguments) async {
  exitCode = await runGovernanceScan(arguments);
}
