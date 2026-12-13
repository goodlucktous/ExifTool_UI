#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

namespace {

// The part of the primary monitor that the taskbar leaves free.
RECT WorkArea() {
  RECT area{};
  ::SystemParametersInfo(SPI_GETWORKAREA, 0, &area, 0);
  return area;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create
  // a new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  // The size the layout was made for, centred on the screen, and never
  // larger than what the taskbar leaves free.
  const RECT work = WorkArea();
  const int work_width = static_cast<int>(work.right - work.left);
  const int work_height = static_cast<int>(work.bottom - work.top);
  int width = work_width - 40;
  int height = work_height - 40;
  if (width > 1320) {
    width = 1320;
  }
  if (height > 860) {
    height = 860;
  }
  const Win32Window::Point origin(work.left + (work_width - width) / 2,
                                  work.top + (work_height - height) / 2);
  const Win32Window::Size size(width, height);
  // The name is written as character codes: the compiler reads this file in
  // the system's code page, which is not UTF-8 everywhere.
  if (!window.Create(L"ExifTool \u6279\u91CF\u5DE5\u5177", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
