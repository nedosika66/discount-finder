import 'package:flutter/services.dart';

/// Звідки взяти скріншот пропозиції.
enum ScreenshotSource { clipboard, file }

/// Не вдалося розпізнати текст. [message] — для користувача.
class ScreenTextException implements Exception {
  final String message;

  const ScreenTextException(this.message);

  @override
  String toString() => message;
}

/// Текст зі скріншота: по варіанту на кожну мову розпізнавання.
abstract class ScreenTextReader {
  /// null — у буфері обміну немає зображення або файл не вибрано.
  Future<List<String>?> read(ScreenshotSource source);
}

/// Розпізнавання засобами Windows (windows/runner/screen_text.cpp).
class WindowsScreenTextReader implements ScreenTextReader {
  static const _channel = MethodChannel('discount_finder/screen_text');

  const WindowsScreenTextReader();

  @override
  Future<List<String>?> read(ScreenshotSource source) async {
    try {
      return await _channel.invokeListMethod<String>(source.name);
    } on MissingPluginException {
      throw const ScreenTextException(
          'Розпізнавання скріншотів працює лише у версії для Windows.');
    } on PlatformException catch (e) {
      throw ScreenTextException(switch (e.code) {
        'read' => 'Не вдалося відкрити файл.',
        _ when e.message == 'no_language' =>
          'У Windows не встановлено жодної мови з розпізнаванням тексту.',
        _ => 'Не вдалося розпізнати зображення: ${e.message}',
      });
    }
  }
}
