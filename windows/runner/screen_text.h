// Канал "discount_finder/screen_text": текст зі скріншота пропозиції.
//
// Методи (результат — список рядків, по одному на мову розпізнавання,
// або null):
//   clipboard — зображення з буфера обміну (null — зображення немає);
//   file      — вибір файлу у вікні (null — нічого не вибрано).
#ifndef RUNNER_SCREEN_TEXT_H_
#define RUNNER_SCREEN_TEXT_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

void RegisterScreenText(flutter::BinaryMessenger* messenger, HWND window);

// Повертає true, якщо повідомлення вікна — готовий результат розпізнавання.
bool HandleScreenTextMessage(UINT message, LPARAM lparam);

#endif  // RUNNER_SCREEN_TEXT_H_
