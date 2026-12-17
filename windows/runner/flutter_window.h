#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <memory>

#include "win32_window.h"

// A window that hosts the VibeNova Flutter view and global Windows media keys.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  static constexpr int kHotkeyPlayPause = 1001;
  static constexpr int kHotkeyStop = 1002;
  static constexpr int kHotkeyNext = 1003;
  static constexpr int kHotkeyPrev = 1004;

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Channel delivering global Win32 media-key events to WindowsMediaAdapter.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      media_channel_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
