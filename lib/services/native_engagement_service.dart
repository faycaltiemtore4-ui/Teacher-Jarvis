import 'package:flutter/services.dart';

class NativeEngagementService {
  static const _channel = MethodChannel('com.teacherjarvis/engagement');

  static Future<bool> startScreenPinning() async {
    try {
      return await _channel.invokeMethod<bool>('startScreenPinning') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> stopScreenPinning() async {
    try {
      return await _channel.invokeMethod<bool>('stopScreenPinning') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isScreenPinned() async {
    try {
      return await _channel.invokeMethod<bool>('isScreenPinned') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isIgnoringBatteryOptimizations() async {
    try {
      return await _channel.invokeMethod<bool>('isIgnoringBatteryOptimizations') ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> requestIgnoreBatteryOptimizations() async {
    try {
      await _channel.invokeMethod('requestIgnoreBatteryOptimizations');
    } catch (_) {}
  }

  static Future<bool> isDndEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('isDndEnabled') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openDndSettings() async {
    try {
      await _channel.invokeMethod('openDndSettings');
    } catch (_) {}
  }

  static Future<double> getAlarmVolumeRatio() async {
    try {
      return await _channel.invokeMethod<double>('getAlarmVolumeRatio') ?? 1.0;
    } catch (_) {
      return 1.0;
    }
  }

  static Future<void> syncAlarmBootPreference({
    required bool enabled,
    required String wakeTime,
    String? scheduledLabel,
  }) async {
    try {
      await _channel.invokeMethod('syncAlarmBootPreference', {
        'enabled': enabled,
        'wakeTime': wakeTime,
        'scheduledLabel': scheduledLabel ?? wakeTime,
      });
    } catch (_) {}
  }

  static Future<bool> startMotionDetector() async {
    try {
      return await _channel.invokeMethod<bool>('startMotionDetector') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<int> getMovementCount() async {
    try {
      return await _channel.invokeMethod<int>('getMovementCount') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> stopMotionDetector() async {
    try {
      await _channel.invokeMethod('stopMotionDetector');
    } catch (_) {}
  }

  static Future<bool> startVoiceRecording(String filePath) async {
    try {
      return await _channel.invokeMethod<bool>('startVoiceRecording', {
        'filePath': filePath,
      }) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String?> stopVoiceRecording() async {
    try {
      return await _channel.invokeMethod<String>('stopVoiceRecording');
    } catch (_) {
      return null;
    }
  }
}
