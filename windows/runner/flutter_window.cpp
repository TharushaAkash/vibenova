#include "flutter_window.h"

#include <optional>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  media_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "com.vibenova.app/windows_media",
          &flutter::StandardMethodCodec::GetInstance());

  // Register global keyboard media keys so playback works while minimised to tray.
  HWND hwnd = GetHandle();
  RegisterHotKey(hwnd, kHotkeyPlayPause, 0, VK_MEDIA_PLAY_PAUSE);
  RegisterHotKey(hwnd, kHotkeyStop, 0, VK_MEDIA_STOP);
  RegisterHotKey(hwnd, kHotkeyNext, 0, VK_MEDIA_NEXT_TRACK);
  RegisterHotKey(hwnd, kHotkeyPrev, 0, VK_MEDIA_PREV_TRACK);

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  HWND hwnd = GetHandle();
  UnregisterHotKey(hwnd, kHotkeyPlayPause);
  UnregisterHotKey(hwnd, kHotkeyStop);
  UnregisterHotKey(hwnd, kHotkeyNext);
  UnregisterHotKey(hwnd, kHotkeyPrev);

  media_channel_.reset();

  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
    case WM_APP + 42:
      ::ShowWindow(hwnd, SW_SHOW);
      ::ShowWindow(hwnd, SW_RESTORE);
      ::SetForegroundWindow(hwnd);
      return 0;
    case WM_HOTKEY:
      if (media_channel_) {
        switch (wparam) {
          case kHotkeyPlayPause:
            media_channel_->InvokeMethod("mediaPlayPause", nullptr);
            return 0;
          case kHotkeyStop:
            media_channel_->InvokeMethod("mediaStop", nullptr);
            return 0;
          case kHotkeyNext:
            media_channel_->InvokeMethod("mediaNext", nullptr);
            return 0;
          case kHotkeyPrev:
            media_channel_->InvokeMethod("mediaPrev", nullptr);
            return 0;
        }
      }
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
