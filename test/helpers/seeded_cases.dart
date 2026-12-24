import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

/// Runs [body] on [count] random cases. A failure prints the seed of its case; pass that as
/// [seed] with `count: 1` to replay it.
Future<void> forSeededCases(
  Future<void> Function(Random random) body, {
  int count = 100,
  int seed = 20261224,
}) async {
  for (var i = 0; i < count; i++) {
    try {
      await body(Random(seed + i));
    } catch (_) {
      printOnFailure('seed: ${seed + i}');
      rethrow;
    }
  }
}
