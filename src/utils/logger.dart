import 'package:logger/logger.dart';
import 'package:flutter/foundation.dart';

final logger = Logger(
  level: kReleaseMode ? Level.warning : Level.debug,
  printer: kReleaseMode ? SimplePrinter() : PrettyPrinter(methodCount: 2),
);
