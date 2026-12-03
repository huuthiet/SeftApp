import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Thin wrapper around `speech_to_text` for Quick Add: prefers Vietnamese,
/// reports partial results, stops after a pause.
class VoiceInput {
  final _speech = SpeechToText();
  bool _ready = false;
  String? _localeId;

  /// Live state for the mic button.
  final listening = ValueNotifier(false);

  bool get isListening => _speech.isListening;

  /// Returns null when listening started, otherwise a user-facing reason.
  Future<String?> start({required void Function(String words, bool isFinal) onResult}) async {
    try {
      if (!_ready) {
        _ready = await _speech.initialize(
          onStatus: (s) => listening.value = s == SpeechToText.listeningStatus,
          onError: (_) => listening.value = false,
        );
        if (!_ready) return 'Không dùng được micro (chưa cấp quyền hoặc thiết bị không hỗ trợ)';
        final locales = await _speech.locales();
        _localeId = locales.where((l) => l.localeId.toLowerCase().replaceAll('-', '_').startsWith('vi')).firstOrNull?.localeId;
      }
      await _speech.listen(
        onResult: (r) => onResult(r.recognizedWords, r.finalResult),
        listenOptions: SpeechListenOptions(
          localeId: _localeId,
          partialResults: true,
          listenMode: ListenMode.dictation,
          pauseFor: const Duration(seconds: 3),
          listenFor: const Duration(seconds: 30),
          cancelOnError: true,
        ),
      );
      listening.value = true;
      return null;
    } catch (e) {
      listening.value = false;
      return 'Không bật được nhận giọng nói';
    }
  }

  /// Whether a Vietnamese recognizer was found (after the first [start]).
  bool get hasVietnamese => _localeId != null;

  Future<void> stop() async {
    listening.value = false;
    if (_ready) await _speech.stop();
  }

  void dispose() {
    if (_ready) _speech.cancel();
    listening.dispose();
  }
}
