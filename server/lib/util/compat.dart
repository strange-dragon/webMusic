// Small stand-ins for the Flutter names the shared code used to import from
// package:flutter/foundation.dart, so those files run in a plain Dart VM.
import 'dart:developer' as developer;

typedef VoidCallback = void Function();

void debugPrint(String message) => developer.log(message, name: 'ypm');
