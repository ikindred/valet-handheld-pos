import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valet_handheld_pos/core/config/app_config.dart';

void main() {
  test('debug tools still follow the current build mode', () {
    expect(AppConfig.debugToolsEnabled, kDebugMode);
  });

  test('receipt printing skip is available outside debug tools', () {
    expect(AppConfig.skipReceiptPrintingEnabled, isTrue);
  });
}
