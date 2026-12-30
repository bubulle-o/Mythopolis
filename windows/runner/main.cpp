#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

// ---------------------------------------------------------------------------
// UNE SEULE FENETRE A LA FOIS
// (commentaires sans accents : le compilateur C++ de Windows les lit mal)
// ---------------------------------------------------------------------------
// Deux Mythopolis ouverts en meme temps ecriraient dans la meme base. Au
// demarrage, l'appli prend donc un "verrou" Windows (mutex), rendu tout seul
// quand elle se ferme, meme apres un plantage.
//
// Retourne true si l'appli peut demarrer (verrou obtenu). Sinon, elle est
// deja ouverte : sa fenetre passe au premier plan, et on retourne false.
static bool CanStart() {
  // Volontairement jamais libere ici : il est garde tant que l'appli tourne
  HANDLE lock = ::CreateMutexW(nullptr, FALSE, L"Local\\Mythopolis_une_seule_fenetre");
  if (lock == nullptr) return true;  // verrou impossible : on demarre quand meme

  // Jusqu'a 25 essais de 0,2 s : l'autre appli est peut-etre en train de
  // s'ouvrir (fenetre pas encore creee) ou de se fermer (verrou bientot libre)
  for (int attempt = 0; attempt < 25; attempt++) {
    DWORD result = ::WaitForSingleObject(lock, 200);
    // WAIT_ABANDONED : l'autre appli s'est arretee sans rendre le verrou
    if (result == WAIT_OBJECT_0 || result == WAIT_ABANDONED) return true;

    // Verrou pris : on cherche la fenetre deja ouverte (sa sorte est ecrite
    // dans win32_window.cpp, son titre dans wWinMain ci-dessous)
    HWND window = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Mythopolis");
    if (window != nullptr) {
      if (::IsIconic(window)) ::ShowWindow(window, SW_RESTORE);  // etait reduite
      ::SetForegroundWindow(window);
      return false;
    }
  }
  return false;
}

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Deja ouverte : on s'arrete la (voir CanStart)
  if (!CanStart()) return EXIT_SUCCESS;

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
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
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"Mythopolis", origin, size)) {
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
