import 'package:test/test.dart';

import 'fixtures/lossless_remote_import_cases.dart';

void main() {
  test(
    'remote lossless import: complete bytes, scoped grant/validator, redirect, cancellation and cleanup',
    runRemoteImportCases,
    timeout: const Timeout(Duration(seconds: 50)),
  );
}
