import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

abstract interface class WakelockService {
  Future<void> setEnabled(bool enabled);
}

class WakelockPlusService implements WakelockService {
  @override
  Future<void> setEnabled(bool enabled) async {
    try {
      await WakelockPlus.toggle(enable: enabled);
    } catch (e) {
      // Non-fatal on unsupported environments (e.g. headless tests).
      debugPrint('Wakelock toggle failed: $e');
    }
  }
}
