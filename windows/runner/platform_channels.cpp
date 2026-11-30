#include "platform_channels.h"

#include <windows.h>
#include <comdef.h>
#include <comutil.h>
#include <gdiplus.h>
#include <shlobj.h>
#include <shellapi.h>
#include <wincodec.h>
#include <wrl/client.h>

#include <algorithm>
#include <cstdio>
#include <exception>
#include <fstream>
#include <iostream>
#include <memory>
#include <sstream>
#include <string>
#include <vector>

#pragma comment(lib, "gdiplus.lib")
#pragma comment(lib, "ole32.lib")
#pragma comment(lib, "oleaut32.lib")

using Microsoft::WRL::ComPtr;

// ============================================================================
// GDI+ Helper
// ============================================================================

static ULONG_PTR gdiplus_token = 0;
static bool gdiplus_initialized = false;

static bool init_gdiplus() {
  if (gdiplus_initialized) return true;

  Gdiplus::GdiplusStartupInput gdiplus_startup_input;
  Gdiplus::Status status = Gdiplus::GdiplusStartup(
      &gdiplus_token, &gdiplus_startup_input, nullptr);
  gdiplus_initialized = (status == Gdiplus::Ok);
  return gdiplus_initialized;
}

static void shutdown_gdiplus() {
  if (gdiplus_initialized) {
    Gdiplus::GdiplusShutdown(gdiplus_token);
    gdiplus_initialized = false;
  }
}

// ============================================================================
// Region Capture (pistisai/region_capture)
// ============================================================================

static bool save_hbitmap_to_png(HBITMAP hBitmap, const std::string& path) {
  if (!init_gdiplus()) return false;

  Gdiplus::Bitmap bitmap(hBitmap, nullptr);
  CLSID encoder_clsid = {};

  // Get PNG encoder CLSID
  UINT num_encoders = 0;
  UINT size = 0;
  Gdiplus::GetImageEncodersSize(&num_encoders, &size);
  if (size == 0) return false;

  std::vector<Gdiplus::ImageCodecInfo> encoders(size);
  Gdiplus::GetImageEncoders(num_encoders, size, encoders.data());

  for (UINT i = 0; i < num_encoders; i++) {
    if (wcscmp(encoders[i].MimeType, L"image/png") == 0) {
      encoder_clsid = encoders[i].Clsid;
      break;
    }
  }

  if (encoder_clsid.Data1 == 0) return false;

  std::wstring wpath(path.begin(), path.end());
  Gdiplus::Status status = bitmap.Save(wpath.c_str(), &encoder_clsid, nullptr);
  return status == Gdiplus::Ok;
}

static flutter::EncodableValue capture_region(
    const flutter::EncodableValue* args) {
  int x = 0, y = 0, width = 0, height = 0;
  std::string path;

  if (args && std::holds_alternative<flutter::EncodableMap>(*args)) {
    auto map = std::get<flutter::EncodableMap>(*args);
    auto it_x = map.find(flutter::EncodableValue("x"));
    auto it_y = map.find(flutter::EncodableValue("y"));
    auto it_w = map.find(flutter::EncodableValue("width"));
    auto it_h = map.find(flutter::EncodableValue("height"));
    auto it_p = map.find(flutter::EncodableValue("path"));

    if (it_x != map.end() && std::holds_alternative<int>(it_x->second))
      x = std::get<int>(it_x->second);
    if (it_y != map.end() && std::holds_alternative<int>(it_y->second))
      y = std::get<int>(it_y->second);
    if (it_w != map.end() && std::holds_alternative<int>(it_w->second))
      width = std::get<int>(it_w->second);
    if (it_h != map.end() && std::holds_alternative<int>(it_h->second))
      height = std::get<int>(it_h->second);
    if (it_p != map.end() && std::holds_alternative<std::string>(it_p->second))
      path = std::get<std::string>(it_p->second);
  }

  if (path.empty() || width <= 0 || height <= 0) {
    return flutter::EncodableValue(false);
  }

  HDC hdc_screen = GetDC(nullptr);
  HDC hdc_mem = CreateCompatibleDC(hdc_screen);
  HBITMAP hBitmap = CreateCompatibleBitmap(hdc_screen, width, height);
  SelectObject(hdc_mem, hBitmap);

  BitBlt(hdc_mem, 0, 0, width, height, hdc_screen, x, y, SRCCOPY);

  bool success = save_hbitmap_to_png(hBitmap, path);

  DeleteObject(hBitmap);
  DeleteDC(hdc_mem);
  ReleaseDC(nullptr, hdc_screen);

  return flutter::EncodableValue(success);
}

static flutter::EncodableValue get_screen_size() {
  HDC hdc_screen = GetDC(nullptr);
  int width = GetDeviceCaps(hdc_screen, HORZRES);
  int height = GetDeviceCaps(hdc_screen, VERTRES);
  ReleaseDC(nullptr, hdc_screen);

  flutter::EncodableMap result;
  result[flutter::EncodableValue("width")] = flutter::EncodableValue(width);
  result[flutter::EncodableValue("height")] = flutter::EncodableValue(height);
  return flutter::EncodableValue(result);
}

static flutter::EncodableValue initialize_region_capture() {
  return flutter::EncodableValue(true);
}

// ============================================================================
// Camera Capture Channel (pistisai/camera_capture)
// ============================================================================

static flutter::EncodableValue camera_initialize() {
  // On Windows, camera access is handled by the camera plugin.
  // This channel provides a native wrapper for future camera operations.
  return flutter::EncodableValue(true);
}

static flutter::EncodableValue camera_list_cameras() {
  // Camera enumeration is handled by the camera plugin on the Dart side.
  flutter::EncodableList result;
  return flutter::EncodableValue(result);
}

static flutter::EncodableValue camera_capture_image(
    const flutter::EncodableValue* args) {
  // Camera image capture is delegated to the camera plugin.
  return flutter::EncodableValue(false);
}

// ============================================================================
// OCR Engine Channel (pistisai/ocr_engine)
// ============================================================================

// Tesseract language codes are ISO 639-2/3, optionally with a script suffix
// (e.g. eng, fra, chi_sim). Reject anything outside this charset.
static bool ocr_is_allowed_language_code(const std::string& code) {
  if (code.size() < 2 || code.size() > 16) {
    return false;
  }
  for (unsigned char c : code) {
    const bool ok =
        (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_';
    if (!ok) {
      return false;
    }
  }
  return true;
}

static bool ocr_build_language_arg(const flutter::EncodableList* languages,
                                   std::string* out) {
  if (!out) {
    return false;
  }
  *out = "eng";
  if (!languages) {
    return true;
  }

  std::string lang;
  for (const auto& item : *languages) {
    if (!std::holds_alternative<std::string>(item)) {
      continue;
    }
    const std::string& code = std::get<std::string>(item);
    if (!ocr_is_allowed_language_code(code)) {
      std::cerr << "[OCR] Rejected invalid language code" << std::endl;
      return false;
    }
    if (!lang.empty()) {
      lang += "+";
    }
    lang += code;
  }
  if (!lang.empty()) {
    *out = lang;
  }
  return true;
}

// Quote a single Windows process argument for CreateProcess (no cmd.exe).
static std::string ocr_quote_windows_arg(const std::string& arg) {
  std::string out = "\"";
  for (size_t i = 0; i < arg.size();) {
    if (arg[i] == '\\') {
      size_t n = 0;
      while (i + n < arg.size() && arg[i + n] == '\\') {
        ++n;
      }
      if (i + n >= arg.size() || arg[i + n] == '"') {
        out.append(n * 2, '\\');
      } else {
        out.append(n, '\\');
      }
      i += n;
    } else if (arg[i] == '"') {
      out += "\\\"";
      ++i;
    } else {
      out += arg[i];
      ++i;
    }
  }
  out += "\"";
  return out;
}

static bool ocr_find_tesseract(std::string* out_path) {
  char buffer[MAX_PATH];
  DWORD n =
      SearchPathA(nullptr, "tesseract.exe", nullptr, MAX_PATH, buffer, nullptr);
  if (n == 0 || n >= MAX_PATH) {
    n = SearchPathA(nullptr, "tesseract", nullptr, MAX_PATH, buffer, nullptr);
  }
  if (n == 0 || n >= MAX_PATH) {
    return false;
  }
  if (out_path) {
    *out_path = buffer;
  }
  return true;
}

// Run tesseract via CreateProcess with an argument vector (no shell).
static std::string ocr_run_tesseract(const std::string& image_path,
                                     const std::string& lang) {
  if (image_path.empty()) {
    return "";
  }

  std::string tesseract_path;
  if (!ocr_find_tesseract(&tesseract_path)) {
    std::cerr << "[OCR] Failed to locate tesseract" << std::endl;
    return "";
  }

  SECURITY_ATTRIBUTES sa{};
  sa.nLength = sizeof(sa);
  sa.bInheritHandle = TRUE;

  HANDLE read_pipe = nullptr;
  HANDLE write_pipe = nullptr;
  if (!CreatePipe(&read_pipe, &write_pipe, &sa, 0)) {
    std::cerr << "[OCR] Failed to create pipe" << std::endl;
    return "";
  }
  SetHandleInformation(read_pipe, HANDLE_FLAG_INHERIT, 0);

  HANDLE nul = CreateFileA("NUL", GENERIC_WRITE, FILE_SHARE_WRITE, &sa,
                           OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);

  STARTUPINFOA si{};
  si.cb = sizeof(si);
  si.dwFlags = STARTF_USESTDHANDLES;
  si.hStdOutput = write_pipe;
  si.hStdError = nul != INVALID_HANDLE_VALUE ? nul : write_pipe;
  si.hStdInput = GetStdHandle(STD_INPUT_HANDLE);

  std::string command_line;
  command_line += ocr_quote_windows_arg(tesseract_path);
  command_line += " ";
  command_line += ocr_quote_windows_arg(image_path);
  command_line += " ";
  command_line += ocr_quote_windows_arg("stdout");
  command_line += " ";
  command_line += ocr_quote_windows_arg("-l");
  command_line += " ";
  command_line += ocr_quote_windows_arg(lang);

  std::vector<char> mutable_cmd(command_line.begin(), command_line.end());
  mutable_cmd.push_back('\0');

  PROCESS_INFORMATION pi{};
  const BOOL created = CreateProcessA(
      tesseract_path.c_str(), mutable_cmd.data(), nullptr, nullptr, TRUE,
      CREATE_NO_WINDOW, nullptr, nullptr, &si, &pi);

  CloseHandle(write_pipe);
  if (nul != INVALID_HANDLE_VALUE) {
    CloseHandle(nul);
  }

  if (!created) {
    CloseHandle(read_pipe);
    std::cerr << "[OCR] Failed to run tesseract" << std::endl;
    return "";
  }

  std::string result;
  char buffer[4096];
  DWORD bytes_read = 0;
  while (ReadFile(read_pipe, buffer, sizeof(buffer), &bytes_read, nullptr) &&
         bytes_read > 0) {
    result.append(buffer, bytes_read);
  }
  CloseHandle(read_pipe);

  WaitForSingleObject(pi.hProcess, INFINITE);
  CloseHandle(pi.hThread);
  CloseHandle(pi.hProcess);

  while (!result.empty() &&
         (result.back() == '\n' || result.back() == '\r')) {
    result.pop_back();
  }
  return result;
}

static flutter::EncodableValue ocr_initialize() {
  if (ocr_find_tesseract(nullptr)) {
    std::cout << "[OCR] Tesseract binary found on system" << std::endl;
    return flutter::EncodableValue(true);
  }
  std::cerr << "[OCR] Tesseract binary not found on system" << std::endl;
  return flutter::EncodableValue(false);
}

static flutter::EncodableValue ocr_extract_text(
    const flutter::EncodableValue* args) {
  std::string image_path;

  if (args && std::holds_alternative<flutter::EncodableMap>(*args)) {
    auto map = std::get<flutter::EncodableMap>(*args);
    auto it = map.find(flutter::EncodableValue("imagePath"));
    if (it != map.end() &&
        std::holds_alternative<std::string>(it->second)) {
      image_path = std::get<std::string>(it->second);
    }
  }

  if (image_path.empty()) {
    return flutter::EncodableValue("");
  }

  return flutter::EncodableValue(ocr_run_tesseract(image_path, "eng"));
}

static flutter::EncodableValue ocr_extract_text_multilingual(
    const flutter::EncodableValue* args) {
  std::string image_path;
  std::string lang = "eng";
  flutter::EncodableList languages;

  if (args && std::holds_alternative<flutter::EncodableMap>(*args)) {
    auto map = std::get<flutter::EncodableMap>(*args);
    auto it_p = map.find(flutter::EncodableValue("imagePath"));
    if (it_p != map.end() &&
        std::holds_alternative<std::string>(it_p->second)) {
      image_path = std::get<std::string>(it_p->second);
    }

    auto it_l = map.find(flutter::EncodableValue("languages"));
    if (it_l != map.end() &&
        std::holds_alternative<flutter::EncodableList>(it_l->second)) {
      languages = std::get<flutter::EncodableList>(it_l->second);
    }
  }

  if (image_path.empty()) {
    return flutter::EncodableValue("");
  }

  if (!ocr_build_language_arg(languages.empty() ? nullptr : &languages,
                              &lang)) {
    return flutter::EncodableValue("");
  }

  return flutter::EncodableValue(ocr_run_tesseract(image_path, lang));
}

static flutter::EncodableValue ocr_dispose() {
  return flutter::EncodableValue(true);
}

// ============================================================================
// Window Manager Channel (pistisai/window_manager)
// ============================================================================

struct WindowInfo {
  std::string id;
  std::string title;
  std::string app_name;
  int x;
  int y;
  int width;
  int height;
  bool is_minimized;
  bool is_maximized;
  bool is_active;
};

static BOOL CALLBACK enum_windows_proc(HWND hwnd, LPARAM lparam) {
  auto* windows = reinterpret_cast<std::vector<WindowInfo>*>(lparam);

  if (!IsWindowVisible(hwnd) || IsIconic(hwnd)) return TRUE;

  char title[256];
  GetWindowTextA(hwnd, title, sizeof(title));
  if (strlen(title) == 0) return TRUE;

  RECT rect;
  GetWindowRect(hwnd, &rect);

  char class_name[256];
  GetClassNameA(hwnd, class_name, sizeof(class_name));

  WindowInfo info;
  info.id = std::to_string(reinterpret_cast<uintptr_t>(hwnd));
  info.title = title;
  info.app_name = class_name;
  info.x = rect.left;
  info.y = rect.top;
  info.width = rect.right - rect.left;
  info.height = rect.bottom - rect.top;
  info.is_minimized = IsIconic(hwnd) ? true : false;
  info.is_maximized = IsZoomed(hwnd) ? true : false;
  info.is_active = (hwnd == GetForegroundWindow());

  windows->push_back(info);
  return TRUE;
}

static flutter::EncodableValue get_windows() {
  std::vector<WindowInfo> windows;
  EnumWindows(enum_windows_proc, reinterpret_cast<LPARAM>(&windows));

  flutter::EncodableList result;
  for (const auto& w : windows) {
    flutter::EncodableMap win_map;
    win_map[flutter::EncodableValue("id")] =
        flutter::EncodableValue(w.id);
    win_map[flutter::EncodableValue("title")] =
        flutter::EncodableValue(w.title);
    win_map[flutter::EncodableValue("appName")] =
        flutter::EncodableValue(w.app_name);
    win_map[flutter::EncodableValue("x")] =
        flutter::EncodableValue(w.x);
    win_map[flutter::EncodableValue("y")] =
        flutter::EncodableValue(w.y);
    win_map[flutter::EncodableValue("width")] =
        flutter::EncodableValue(w.width);
    win_map[flutter::EncodableValue("height")] =
        flutter::EncodableValue(w.height);
    win_map[flutter::EncodableValue("isMinimized")] =
        flutter::EncodableValue(w.is_minimized);
    win_map[flutter::EncodableValue("isMaximized")] =
        flutter::EncodableValue(w.is_maximized);
    win_map[flutter::EncodableValue("isActive")] =
        flutter::EncodableValue(w.is_active);
    result.push_back(flutter::EncodableValue(win_map));
  }

  return flutter::EncodableValue(result);
}

static flutter::EncodableValue focus_window(
    const flutter::EncodableValue* args) {
  std::string window_id;
  if (args && std::holds_alternative<flutter::EncodableMap>(*args)) {
    auto map = std::get<flutter::EncodableMap>(*args);
    auto it = map.find(flutter::EncodableValue("windowId"));
    if (it != map.end() &&
        std::holds_alternative<std::string>(it->second)) {
      window_id = std::get<std::string>(it->second);
    }
  }

  if (window_id.empty()) return flutter::EncodableValue(false);

  HWND hwnd = reinterpret_cast<HWND>(
      static_cast<uintptr_t>(std::stoull(window_id)));
  SetForegroundWindow(hwnd);
  return flutter::EncodableValue(true);
}

static flutter::EncodableValue move_window(
    const flutter::EncodableValue* args) {
  std::string window_id;
  int x = 0, y = 0;

  if (args && std::holds_alternative<flutter::EncodableMap>(*args)) {
    auto map = std::get<flutter::EncodableMap>(*args);
    auto it_id = map.find(flutter::EncodableValue("windowId"));
    auto it_x = map.find(flutter::EncodableValue("x"));
    auto it_y = map.find(flutter::EncodableValue("y"));
    if (it_id != map.end() &&
        std::holds_alternative<std::string>(it_id->second))
      window_id = std::get<std::string>(it_id->second);
    if (it_x != map.end() && std::holds_alternative<int>(it_x->second))
      x = std::get<int>(it_x->second);
    if (it_y != map.end() && std::holds_alternative<int>(it_y->second))
      y = std::get<int>(it_y->second);
  }

  if (window_id.empty()) return flutter::EncodableValue(false);

  HWND hwnd = reinterpret_cast<HWND>(
      static_cast<uintptr_t>(std::stoull(window_id)));
  SetWindowPos(hwnd, nullptr, x, y, 0, 0,
               SWP_NOSIZE | SWP_NOZORDER);
  return flutter::EncodableValue(true);
}

static flutter::EncodableValue resize_window(
    const flutter::EncodableValue* args) {
  std::string window_id;
  int width = 0, height = 0;

  if (args && std::holds_alternative<flutter::EncodableMap>(*args)) {
    auto map = std::get<flutter::EncodableMap>(*args);
    auto it_id = map.find(flutter::EncodableValue("windowId"));
    auto it_w = map.find(flutter::EncodableValue("width"));
    auto it_h = map.find(flutter::EncodableValue("height"));
    if (it_id != map.end() &&
        std::holds_alternative<std::string>(it_id->second))
      window_id = std::get<std::string>(it_id->second);
    if (it_w != map.end() && std::holds_alternative<int>(it_w->second))
      width = std::get<int>(it_w->second);
    if (it_h != map.end() && std::holds_alternative<int>(it_h->second))
      height = std::get<int>(it_h->second);
  }

  if (window_id.empty()) return flutter::EncodableValue(false);

  HWND hwnd = reinterpret_cast<HWND>(
      static_cast<uintptr_t>(std::stoull(window_id)));
  SetWindowPos(hwnd, nullptr, 0, 0, width, height,
               SWP_NOMOVE | SWP_NOZORDER);
  return flutter::EncodableValue(true);
}

static flutter::EncodableValue minimize_window(
    const flutter::EncodableValue* args) {
  std::string window_id;
  if (args && std::holds_alternative<flutter::EncodableMap>(*args)) {
    auto map = std::get<flutter::EncodableMap>(*args);
    auto it = map.find(flutter::EncodableValue("windowId"));
    if (it != map.end() &&
        std::holds_alternative<std::string>(it->second))
      window_id = std::get<std::string>(it->second);
  }

  if (window_id.empty()) return flutter::EncodableValue(false);

  HWND hwnd = reinterpret_cast<HWND>(
      static_cast<uintptr_t>(std::stoull(window_id)));
  ShowWindow(hwnd, SW_MINIMIZE);
  return flutter::EncodableValue(true);
}

static flutter::EncodableValue maximize_window(
    const flutter::EncodableValue* args) {
  std::string window_id;
  if (args && std::holds_alternative<flutter::EncodableMap>(*args)) {
    auto map = std::get<flutter::EncodableMap>(*args);
    auto it = map.find(flutter::EncodableValue("windowId"));
    if (it != map.end() &&
        std::holds_alternative<std::string>(it->second))
      window_id = std::get<std::string>(it->second);
  }

  if (window_id.empty()) return flutter::EncodableValue(false);

  HWND hwnd = reinterpret_cast<HWND>(
      static_cast<uintptr_t>(std::stoull(window_id)));
  ShowWindow(hwnd, SW_MAXIMIZE);
  return flutter::EncodableValue(true);
}

static flutter::EncodableValue toggle_maximize(
    const flutter::EncodableValue* args) {
  std::string window_id;
  if (args && std::holds_alternative<flutter::EncodableMap>(*args)) {
    auto map = std::get<flutter::EncodableMap>(*args);
    auto it = map.find(flutter::EncodableValue("windowId"));
    if (it != map.end() &&
        std::holds_alternative<std::string>(it->second))
      window_id = std::get<std::string>(it->second);
  }

  if (window_id.empty()) return flutter::EncodableValue(false);

  HWND hwnd = reinterpret_cast<HWND>(
      static_cast<uintptr_t>(std::stoull(window_id)));
  if (IsZoomed(hwnd)) {
    ShowWindow(hwnd, SW_RESTORE);
  } else {
    ShowWindow(hwnd, SW_MAXIMIZE);
  }
  return flutter::EncodableValue(true);
}

static flutter::EncodableValue close_window(
    const flutter::EncodableValue* args) {
  std::string window_id;
  if (args && std::holds_alternative<flutter::EncodableMap>(*args)) {
    auto map = std::get<flutter::EncodableMap>(*args);
    auto it = map.find(flutter::EncodableValue("windowId"));
    if (it != map.end() &&
        std::holds_alternative<std::string>(it->second))
      window_id = std::get<std::string>(it->second);
  }

  if (window_id.empty()) return flutter::EncodableValue(false);

  HWND hwnd = reinterpret_cast<HWND>(
      static_cast<uintptr_t>(std::stoull(window_id)));
  PostMessage(hwnd, WM_CLOSE, 0, 0);
  return flutter::EncodableValue(true);
}

// ============================================================================
// Method Call Handler
// ============================================================================

using ChannelResult = flutter::MethodResult<flutter::EncodableValue>;

// pistisai/region_capture
static void HandleRegionCaptureCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<ChannelResult> result) {
  const auto& method = call.method_name();
  const auto* args = call.arguments();
  if (method == "captureRegion") {
    result->Success(capture_region(args));
  } else if (method == "getScreenSize") {
    result->Success(get_screen_size());
  } else if (method == "initialize") {
    result->Success(initialize_region_capture());
  } else {
    result->NotImplemented();
  }
}

// pistisai/window_manager
static void HandleWindowManagerCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<ChannelResult> result) {
  const auto& method = call.method_name();
  const auto* args = call.arguments();
  try {
    if (method == "getWindows") {
      result->Success(get_windows());
    } else if (method == "focusWindow") {
      result->Success(focus_window(args));
    } else if (method == "moveWindow") {
      result->Success(move_window(args));
    } else if (method == "resizeWindow") {
      result->Success(resize_window(args));
    } else if (method == "minimizeWindow") {
      result->Success(minimize_window(args));
    } else if (method == "maximizeWindow") {
      result->Success(maximize_window(args));
    } else if (method == "toggleMaximize") {
      result->Success(toggle_maximize(args));
    } else if (method == "closeWindow") {
      result->Success(close_window(args));
    } else {
      result->NotImplemented();
    }
  } catch (const std::exception&) {
    // Malformed window id (non-numeric or out of range): report an error
    // instead of letting the exception terminate the process.
    result->Error("invalid_argument", "Malformed window argument");
  }
}

// pistisai/camera_capture
static void HandleCameraCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<ChannelResult> result) {
  const auto& method = call.method_name();
  const auto* args = call.arguments();
  if (method == "cameraInitialize") {
    result->Success(camera_initialize());
  } else if (method == "cameraListCameras") {
    result->Success(camera_list_cameras());
  } else if (method == "cameraCaptureImage") {
    result->Success(camera_capture_image(args));
  } else {
    result->NotImplemented();
  }
}

// pistisai/ocr_engine
static void HandleOcrCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<ChannelResult> result) {
  const auto& method = call.method_name();
  const auto* args = call.arguments();
  if (method == "ocrInitialize") {
    result->Success(ocr_initialize());
  } else if (method == "ocrExtractText") {
    result->Success(ocr_extract_text(args));
  } else if (method == "ocrExtractTextMultilingual") {
    result->Success(ocr_extract_text_multilingual(args));
  } else if (method == "ocrDispose") {
    result->Success(ocr_dispose());
  } else {
    result->NotImplemented();
  }
}

// ============================================================================
// Registration
// ============================================================================

void RegisterPlatformChannels(flutter::PluginRegistrar& registrar) {
  auto make_channel = [&registrar](const char* name, auto handler) {
    auto channel =
        std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
            registrar.messenger(), name,
            &flutter::StandardMethodCodec::GetInstance());
    channel->SetMethodCallHandler(
        [handler](const flutter::MethodCall<flutter::EncodableValue>& call,
                  std::unique_ptr<ChannelResult> result) {
          handler(call, std::move(result));
        });
    // Channels are not plugins; release ownership so they live for the
    // process lifetime and their method-call handlers stay valid.
    (void)channel.release();
  };

  make_channel("pistisai/region_capture", HandleRegionCaptureCall);
  make_channel("pistisai/window_manager", HandleWindowManagerCall);
  make_channel("pistisai/camera_capture", HandleCameraCall);
  make_channel("pistisai/ocr_engine", HandleOcrCall);
}
