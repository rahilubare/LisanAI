import 'package:flutter/services.dart';

import '../models/assistant_models.dart';

/// Bridge to native Kotlin `DeviceInfoChannel` & `CactusBridgeChannel`.
class DeviceInfoChannel {
  static const MethodChannel _deviceChannel =
      MethodChannel('dev.personalai/device');
  static const MethodChannel _cactusChannel =
      MethodChannel('dev.personalai/cactus_bridge');

  void setMemoryPressureHandler(void Function(int level) onTrimMemory) {
    _deviceChannel.setMethodCallHandler((call) async {
      if (call.method == 'onMemoryPressure') {
        final args = call.arguments as Map<dynamic, dynamic>?;
        final level = (args?['level'] as num?)?.toInt() ?? 0;
        onTrimMemory(level);
      }
    });
  }

  Future<DeviceProfile?> getDeviceProfile() async {
    try {
      final result =
          await _deviceChannel.invokeMethod<Map<dynamic, dynamic>>(
        'getDeviceProfile',
      );
      if (result == null) return null;
      return DeviceProfile.fromMap(result);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<bool> isNetworkConnected() async {
    try {
      return await _deviceChannel.invokeMethod<bool>('isNetworkConnected') ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> openBatteryOptimizationSettings() async {
    try {
      return await _deviceChannel
              .invokeMethod<bool>('openBatteryOptimizationSettings') ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> openAppSettings() async {
    try {
      return await _deviceChannel.invokeMethod<bool>('openAppSettings') ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<Map<String, String>> getCactusBridgeStatus() async {
    try {
      final result =
          await _cactusChannel.invokeMethod<Map<dynamic, dynamic>>('getStatus');
      return {
        'available': '${result?['available'] ?? false}',
        'reason': '${result?['reason'] ?? 'Unavailable'}',
        'referenceUrl': '${result?['referenceUrl'] ?? ''}',
      };
    } catch (_) {
      return {
        'available': 'false',
        'reason': 'Cactus Android bridge is inactive in Phase 1. '
            'Using llama.cpp via llamadart.',
        'referenceUrl': 'https://github.com/cactus-compute/engine/issues/795',
      };
    }
  }
}
