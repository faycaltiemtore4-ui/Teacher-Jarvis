import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'native_engagement_service.dart';

class SpeechService {
  static final FlutterTts _tts = FlutterTts();
  static final SpeechToText _stt = SpeechToText();
  static final AudioPlayer _player = AudioPlayer();
  static bool _ttsReady = false;
  static bool _sttInitialized = false;
  static VoidCallback? _activeOnStopped;

  static Future<void> speak(String text, {double rate = 0.95}) async {
    try {
      if (!_ttsReady) {
        await _tts.setLanguage('en-US');
        _ttsReady = true;
      }
      await _tts.setSpeechRate((rate * 0.52).clamp(0.28, 0.85));
      await _tts.speak(text);
    } catch (_) {
      // Ignore missing platform TTS engine gracefully
    }
  }

  static Future<void> stopSpeaking() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }

  static Future<bool> startListening({
    required void Function(String text) onResult,
    VoidCallback? onStopped,
  }) async {
    try {
      _activeOnStopped = onStopped;
      if (!_sttInitialized) {
        _sttInitialized = await _stt.initialize(
          onStatus: (status) {
            if (status == 'done' || status == 'notListening') {
              _activeOnStopped?.call();
            }
          },
          onError: (_) {
            _activeOnStopped?.call();
          },
        );
      }
      if (!_sttInitialized && !_stt.isAvailable) {
        _activeOnStopped?.call();
        return false;
      }
      var lastRecognized = '';
      var delivered = false;
      await _stt.listen(
        localeId: 'en_US',
        listenOptions: SpeechListenOptions(
          listenMode: ListenMode.confirmation,
          partialResults: true,
        ),
        onResult: (result) {
          if (result.recognizedWords.isNotEmpty) {
            lastRecognized = result.recognizedWords;
          }
          if (result.finalResult && lastRecognized.isNotEmpty && !delivered) {
            delivered = true;
            onResult(lastRecognized);
            _activeOnStopped?.call();
          }
        },
      );
      return true;
    } catch (_) {
      _activeOnStopped?.call();
      return false;
    }
  }

  static Future<void> stopListening() async {
    try {
      if (_stt.isListening) {
        await _stt.stop();
      }
    } catch (_) {
    } finally {
      _activeOnStopped?.call();
      _activeOnStopped = null;
    }
  }

  static Future<String?> startMilestoneRecording(String milestone) async {
    final status = await Permission.microphone.request();
    if (!status.isGranted) return null;
    final dir = await getApplicationDocumentsDirectory();
    final filePath = p.join(
      dir.path,
      'voice_proofs',
      'voice_${milestone}_${DateTime.now().millisecondsSinceEpoch}.m4a',
    );
    final ok = await NativeEngagementService.startVoiceRecording(filePath);
    return ok ? filePath : null;
  }

  static Future<String?> stopMilestoneRecording() async {
    return NativeEngagementService.stopVoiceRecording();
  }

  static Future<void> playLocalRecording(String filePath) async {
    try {
      if (!File(filePath).existsSync()) return;
      await _player.stop();
      await _player.play(DeviceFileSource(filePath));
    } catch (_) {}
  }

  static Future<void> stopLocalPlayback() async {
    try {
      await _player.stop();
    } catch (_) {}
  }

  static Future<void> stop() async {
    await stopSpeaking();
    await stopListening();
    await stopLocalPlayback();
  }

  static Future<void> dispose() async {
    await stop();
    await _player.dispose();
  }
}
