#include "ocr.h"

#include <windows.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Globalization.h>
#include <winrt/Windows.Graphics.Imaging.h>
#include <winrt/Windows.Media.Ocr.h>
#include <winrt/Windows.Storage.Streams.h>

#include <cstdlib>
#include <cstring>
#include <exception>
#include <string>

using namespace winrt;
using namespace winrt::Windows::Globalization;
using namespace winrt::Windows::Graphics::Imaging;
using namespace winrt::Windows::Media::Ocr;
using namespace winrt::Windows::Storage::Streams;

namespace {

void CopyError(const std::string& message, char* out, size_t size) {
  if (out == nullptr || size == 0) return;
  size_t length = message.size() < size - 1 ? message.size() : size - 1;
  std::memcpy(out, message.data(), length);
  out[length] = '\0';
}

SoftwareBitmap Decode(const unsigned char* data, size_t size) {
  InMemoryRandomAccessStream stream;
  DataWriter writer(stream);
  writer.WriteBytes(array_view<const uint8_t>(data, data + size));
  writer.StoreAsync().get();
  writer.DetachStream();
  stream.Seek(0);
  BitmapDecoder decoder = BitmapDecoder::CreateAsync(stream).get();

  // Розпізнавання має межу розміру зображення: більші зменшуємо.
  uint32_t width = decoder.PixelWidth();
  uint32_t height = decoder.PixelHeight();
  uint32_t limit = OcrEngine::MaxImageDimension();
  BitmapTransform transform;
  if (width > limit || height > limit) {
    double scale = static_cast<double>(limit) / (width > height ? width : height);
    transform.ScaledWidth(static_cast<uint32_t>(width * scale));
    transform.ScaledHeight(static_cast<uint32_t>(height * scale));
  }
  return decoder
      .GetSoftwareBitmapAsync(BitmapPixelFormat::Bgra8,
                              BitmapAlphaMode::Premultiplied, transform,
                              ExifOrientationMode::RespectExifOrientation,
                              ColorManagementMode::DoNotColorManage)
      .get();
}

std::string Recognize(const OcrEngine& engine, const SoftwareBitmap& bitmap) {
  std::wstring text;
  for (const OcrLine& line : engine.RecognizeAsync(bitmap).get().Lines()) {
    text += line.Text();
    text += L'\n';
  }
  return to_string(text);
}

}  // namespace

char* OcrRecognize(const unsigned char* data, size_t size, char* error,
                   size_t error_size) {
  try {
    init_apartment(apartment_type::multi_threaded);
    SoftwareBitmap bitmap = Decode(data, size);
    std::string out;
    for (const wchar_t* tag : {L"uk", L"ru", L"en-US"}) {
      Language language(tag);
      if (!OcrEngine::IsLanguageSupported(language)) continue;
      OcrEngine engine = OcrEngine::TryCreateFromLanguage(language);
      if (!engine) continue;
      if (!out.empty()) out += '\x1e';
      out += Recognize(engine, bitmap);
    }
    if (out.empty()) {
      OcrEngine engine = OcrEngine::TryCreateFromUserProfileLanguages();
      if (!engine) {
        CopyError("no_language", error, error_size);
        return nullptr;
      }
      out = Recognize(engine, bitmap);
    }
    char* result = static_cast<char*>(std::malloc(out.size() + 1));
    if (result == nullptr) return nullptr;
    std::memcpy(result, out.c_str(), out.size() + 1);
    return result;
  } catch (const hresult_error& e) {
    CopyError(to_string(e.message()), error, error_size);
  } catch (const std::exception& e) {
    CopyError(e.what(), error, error_size);
  } catch (...) {
    CopyError("unknown", error, error_size);
  }
  return nullptr;
}

void OcrFree(char* text) { std::free(text); }
