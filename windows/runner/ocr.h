// Розпізнавання тексту на зображенні засобами Windows (Windows.Media.Ocr).
//
// Окрема бібліотека з простим C-інтерфейсом: їй потрібні винятки C++
// і C++20, а решта програми збирається без винятків.
#ifndef RUNNER_OCR_H_
#define RUNNER_OCR_H_

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

// Розпізнає текст на закодованому зображенні (PNG, JPEG, BMP…).
// Повертає UTF-8: по тексту на кожну доступну мову розпізнавання
// (українська, російська, англійська — у цьому порядку), розділені '\x1e'.
// Звільняти через OcrFree. При помилці — nullptr і опис у |error|.
char* OcrRecognize(const unsigned char* data, size_t size, char* error,
                   size_t error_size);

void OcrFree(char* text);

#ifdef __cplusplus
}
#endif

#endif  // RUNNER_OCR_H_
