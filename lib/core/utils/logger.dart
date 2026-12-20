import 'dart:developer' as dev;

import 'package:flutter/foundation.dart';

/// Minimal structured logger. Debug builds log everything; release builds log
/// warnings and errors only (to logcat through `dart:developer`).
class AppLogger {
  const AppLogger();

  void d(String msg) {
    if (kDebugMode) dev.log(msg, name: 'scorvia');
  }

  void w(String msg, [Object? error, StackTrace? st]) =>
      dev.log(msg, name: 'scorvia', level: 900, error: error, stackTrace: st);

  void e(String msg, [Object? error, StackTrace? st]) =>
      dev.log(msg, name: 'scorvia', level: 1000, error: error, stackTrace: st);
}

const log = AppLogger();
