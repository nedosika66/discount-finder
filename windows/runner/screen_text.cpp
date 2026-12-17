#include "screen_text.h"

#include <commdlg.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include <cstring>
#include <fstream>
#include <iterator>
#include <memory>
#include <string>
#include <thread>
#include <vector>

#include "ocr.h"

namespace {

using flutter::EncodableList;
using flutter::EncodableValue;
using flutter::MethodCall;
using flutter::MethodResult;

// Розпізнавання йде в окремому потоці, а відповідь Flutter треба дати
// з потоку вікна: потік надсилає це повідомлення з готовою задачею.
constexpr UINT kRecognized = WM_APP + 0x51;

struct Job {
  std::unique_ptr<MethodResult<EncodableValue>> result;
  std::vector<unsigned char> image;
  std::string text;
  std::string error;
  bool ok = false;
};

HWND g_window = nullptr;
std::unique_ptr<flutter::MethodChannel<EncodableValue>> g_channel;

std::vector<unsigned char> ReadAll(const std::wstring& path) {
  std::ifstream file(path, std::ios::binary);
  if (!file) return {};
  return std::vector<unsigned char>(std::istreambuf_iterator<char>(file),
                                    std::istreambuf_iterator<char>());
}

// Зображення з буфера обміну як BMP-файл (або вміст скопійованого файлу).
std::vector<unsigned char> ClipboardImage() {
  std::vector<unsigned char> out;
  if (!OpenClipboard(g_window)) return out;
  HANDLE dib = GetClipboardData(CF_DIB);
  HANDLE drop = dib ? nullptr : GetClipboardData(CF_HDROP);
  if (dib) {
    const auto* bits = static_cast<const unsigned char*>(GlobalLock(dib));
    SIZE_T size = GlobalSize(dib);
    if (bits != nullptr && size > sizeof(BITMAPINFOHEADER)) {
      const auto* info = reinterpret_cast<const BITMAPINFOHEADER*>(bits);
      DWORD colors = info->biClrUsed;
      if (colors == 0 && info->biBitCount <= 8) colors = 1u << info->biBitCount;
      DWORD masks = info->biCompression == BI_BITFIELDS &&
                            info->biSize == sizeof(BITMAPINFOHEADER)
                        ? 12
                        : 0;
      BITMAPFILEHEADER header = {};
      header.bfType = 0x4D42;  // "BM"
      header.bfSize = static_cast<DWORD>(sizeof(header) + size);
      header.bfOffBits = static_cast<DWORD>(sizeof(header) + info->biSize +
                                            masks + colors * 4);
      out.resize(sizeof(header));
      std::memcpy(out.data(), &header, sizeof(header));
      out.insert(out.end(), bits, bits + size);
    }
    GlobalUnlock(dib);
  } else if (drop) {
    wchar_t path[MAX_PATH] = L"";
    if (DragQueryFileW(static_cast<HDROP>(drop), 0, path, MAX_PATH) > 0) {
      out = ReadAll(path);
    }
  }
  CloseClipboard();
  return out;
}

std::wstring PickImage() {
  wchar_t path[MAX_PATH] = L"";
  OPENFILENAMEW dialog = {};
  dialog.lStructSize = sizeof(dialog);
  dialog.hwndOwner = g_window;
  // «Зображення».
  dialog.lpstrFilter =
      L"\u0417\u043e\u0431\u0440\u0430\u0436\u0435\u043d\u043d\u044f\0"
      L"*.png;*.jpg;*.jpeg;*.bmp;*.gif;*.tif;*.tiff\0";
  dialog.lpstrFile = path;
  dialog.nMaxFile = MAX_PATH;
  dialog.Flags = OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR;
  return GetOpenFileNameW(&dialog) ? std::wstring(path) : std::wstring();
}

void Recognize(Job* job) {
  char error[512] = "";
  char* text =
      OcrRecognize(job->image.data(), job->image.size(), error, sizeof(error));
  if (text != nullptr) {
    job->text = text;
    job->ok = true;
    OcrFree(text);
  } else {
    job->error = error;
  }
  if (!PostMessage(g_window, kRecognized, 0, reinterpret_cast<LPARAM>(job))) {
    delete job;
  }
}

void HandleCall(const MethodCall<EncodableValue>& call,
                std::unique_ptr<MethodResult<EncodableValue>> result) {
  std::vector<unsigned char> image;
  if (call.method_name() == "clipboard") {
    image = ClipboardImage();
  } else if (call.method_name() == "file") {
    std::wstring path = PickImage();
    if (path.empty()) {
      result->Success();
      return;
    }
    image = ReadAll(path);
    if (image.empty()) {
      result->Error("read", "file");
      return;
    }
  } else {
    result->NotImplemented();
    return;
  }
  if (image.empty()) {
    result->Success();
    return;
  }
  Job* job = new Job();
  job->result = std::move(result);
  job->image = std::move(image);
  std::thread(Recognize, job).detach();
}

}  // namespace

void RegisterScreenText(flutter::BinaryMessenger* messenger, HWND window) {
  g_window = window;
  g_channel = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "discount_finder/screen_text",
      &flutter::StandardMethodCodec::GetInstance());
  g_channel->SetMethodCallHandler(HandleCall);
}

bool HandleScreenTextMessage(UINT message, LPARAM lparam) {
  if (message != kRecognized) return false;
  std::unique_ptr<Job> job(reinterpret_cast<Job*>(lparam));
  if (!job->ok) {
    job->result->Error("ocr", job->error);
    return true;
  }
  EncodableList texts;
  size_t start = 0;
  while (true) {
    size_t end = job->text.find('\x1e', start);
    texts.emplace_back(job->text.substr(start, end - start));
    if (end == std::string::npos) break;
    start = end + 1;
  }
  job->result->Success(EncodableValue(texts));
  return true;
}
