import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../utils/app_logger.dart';

/// Search's mic button (Feature 47 / BACKLOG-AA30): one spoken request,
/// words streamed into the Search field as they're recognised.
///
/// Swappable via [instance] so widget tests don't touch the platform plugin.
abstract class VoiceSearch {
  static VoiceSearch instance = SpeechToTextVoiceSearch();

  /// Platforms `speech_to_text` has an implementation for. Linux has none,
  /// so the mic isn't shown there at all.
  static bool get platformSupported =>
      debugPlatformSupportedOverride ?? (!kIsWeb && (Platform.isAndroid || Platform.isWindows));

  @visibleForTesting
  static bool? debugPlatformSupportedOverride;

  /// Starts listening. [onWords] gets the words so far (and once more with
  /// `isFinal`); [onDone] fires once when listening ends for any reason.
  /// [onUnavailable] fires (before [onDone]) when the device can't do speech
  /// recognition at all — no recogniser, mic permission refused. [prompt] is
  /// shown by Android's own voice dialog when that's used.
  Future<void> start({
    required void Function(String words, bool isFinal) onWords,
    required VoidCallback onDone,
    required VoidCallback onUnavailable,
    String? prompt,
  });

  Future<void> stop();
}

class SpeechToTextVoiceSearch implements VoiceSearch {
  static const _channel = MethodChannel('com.scrunchee/voice');

  final SpeechToText _speech = SpeechToText();

  // The current session's callbacks. `SpeechToText.initialize` only registers
  // its listeners on its first call, so they forward to whichever session is
  // current.
  void Function(String words, bool isFinal)? _onWords;
  VoidCallback? _onDone;
  VoidCallback? _onUnavailable;
  String? _prompt;
  bool _heardWords = false;

  /// Android's "Speak now" dialog is open; the in-app recogniser's late
  /// status/error callbacks for the failed attempt are ignored meanwhile.
  bool _dialogOpen = false;

  /// After the in-app recogniser fails once on Android, the rest of the
  /// session goes straight to the dialog (a vivo phone on Android 16 answered
  /// every listen with `error_client`, 2026-10-15).
  bool _useSystemDialog = false;
  bool _described = false;

  /// The plugin reports "not listening" before the error that caused it
  /// (the error is posted later on Android's main thread), so a stop with
  /// nothing heard waits briefly in case an error follows.
  Timer? _pendingFinish;

  /// Errors that mean the recogniser itself failed, not that nobody spoke —
  /// only these switch to the dialog.
  static const _recogniserFailures = {
    'error_client',
    'error_server_disconnected',
    'error_language_not_supported',
    'error_language_unavailable',
    'error_audio_error',
  };

  void _finish() {
    _pendingFinish?.cancel();
    _pendingFinish = null;
    if (_dialogOpen) return;
    final done = _onDone;
    _onWords = null;
    _onDone = null;
    _onUnavailable = null;
    done?.call();
  }

  void _unavailable() {
    _onUnavailable?.call();
    _finish();
  }

  @override
  Future<void> start({
    required void Function(String words, bool isFinal) onWords,
    required VoidCallback onDone,
    required VoidCallback onUnavailable,
    String? prompt,
  }) async {
    _onWords = onWords;
    _onDone = onDone;
    _onUnavailable = onUnavailable;
    _prompt = prompt;
    _heardWords = false;
    if (_useSystemDialog) return _systemDialog();
    try {
      final available = await _speech.initialize(onStatus: _onStatus, onError: _onError);
      if (!available) return await _fallBackOrGiveUp('not available');
      await _speech.listen(
        onResult: (result) {
          if (result.recognizedWords.isNotEmpty) _heardWords = true;
          _onWords?.call(result.recognizedWords, result.finalResult);
          if (result.finalResult) _finish();
        },
        listenOptions: SpeechListenOptions(listenMode: ListenMode.search, partialResults: true, cancelOnError: true),
      );
    } catch (e) {
      appLogger.w('Voice search unavailable', error: e);
      await _fallBackOrGiveUp('$e');
    }
  }

  void _onStatus(String status) {
    if (status != SpeechToText.doneStatus && status != SpeechToText.notListeningStatus) return;
    if (_heardWords || !_canUseSystemDialog) return _finish();
    _pendingFinish ??= Timer(const Duration(milliseconds: 500), _finish);
  }

  void _onError(SpeechRecognitionError error) {
    appLogger.w('Voice search error: ${error.errorMsg}');
    if (_dialogOpen || _onDone == null) return;
    // Nothing heard yet: the recogniser itself failed, so try the dialog.
    // Once words have come through, an error just ends the session.
    final failed = _recogniserFailures.contains(error.errorMsg) || error.errorMsg.startsWith('error_unknown');
    if (!_heardWords && failed && _canUseSystemDialog) {
      _pendingFinish?.cancel();
      _pendingFinish = null;
      unawaited(_fallBackOrGiveUp(error.errorMsg));
    } else {
      _finish();
    }
  }

  bool get _canUseSystemDialog => !kIsWeb && Platform.isAndroid;

  Future<void> _fallBackOrGiveUp(String reason) async {
    if (!_canUseSystemDialog) return _unavailable();
    _useSystemDialog = true;
    appLogger.i('Voice search: in-app recogniser failed ($reason), using the system voice dialog');
    unawaited(_describeOnce());
    await _systemDialog();
  }

  /// Android's own "Speak now" dialog; its one result goes in as final.
  Future<void> _systemDialog() async {
    if (_dialogOpen) return;
    _dialogOpen = true;
    try {
      final result = await _channel.invokeMapMethod<String, Object?>('recognize', {'prompt': _prompt});
      _dialogOpen = false;
      if (result?['available'] != true) {
        appLogger.w('Voice search: no system voice dialog on this device');
        return _unavailable();
      }
      final text = result?['text'] as String?;
      if (text != null && text.isNotEmpty) _onWords?.call(text, true);
      _finish();
    } on PlatformException catch (e) {
      _dialogOpen = false;
      if (e.code == 'busy') return;
      appLogger.w('Voice search: system voice dialog failed', error: e);
      _unavailable();
    } on MissingPluginException {
      _dialogOpen = false;
      _unavailable();
    }
  }

  /// Logs the device's speech services once, for diagnosing devices where
  /// the in-app recogniser fails.
  Future<void> _describeOnce() async {
    if (_described) return;
    _described = true;
    try {
      final info = await _channel.invokeMapMethod<String, Object?>('describe');
      appLogger.i(
        'Voice search: recognition services=${info?['services']} dialog=${info?['dialog']} default=${info?['default']}',
      );
    } catch (_) {}
  }

  @override
  Future<void> stop() async {
    if (_dialogOpen) return; // the dialog has its own cancel
    try {
      await _speech.stop();
    } catch (_) {}
    _finish();
  }
}
