// AppBridge.h
// C-visible interface for the Objective-C / Swift bridge.
// Include this from C files; the implementation is in AppBridge.m.

#ifndef APP_BRIDGE_H
#define APP_BRIDGE_H

#include <SDL3/SDL.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

// Call once from SDL_AppInit after the window is created.
void AppBridge_Init(SDL_Window *sdl_window);

// Opens the SwiftUI dialog on top of the SDL window.
// Results come back via on_dialog_closed() in main.c.
void AppBridge_ShowDialog(void);

// Call from SDL_AppQuit.
void AppBridge_Shutdown(void);

#ifdef __cplusplus
}
#endif

#endif /* APP_BRIDGE_H */
