// main.c
// Demonstrates SDL3 callback API coexisting with SwiftUI dialogs.
// Build with: clang -x objective-c main.c AppBridge.m -framework SDL3 ...
// or add to an Xcode project alongside the Swift files.

#include <SDL3/SDL.h>
#include <SDL3/SDL_main.h>
#include <stdbool.h>
#include "AppBridge.h"

// ---------------------------------------------------------------------------
// Application state
// ---------------------------------------------------------------------------

typedef enum {
    APP_STATE_TITLE,        // title screen, SDL owns everything
    APP_STATE_DIALOG,       // SwiftUI dialog open, SDL yields controller input
} AppState;

typedef struct {
    SDL_Window   *window;
    SDL_Renderer *renderer;
    AppState      state;
} AppData;

static AppData *g_app = NULL;

// Called by the Swift bridge when the dialog closes.
void on_dialog_closed(bool confirmed, const char *player_name, const char *match_name) {
    if (!g_app) return;
    g_app->state = APP_STATE_TITLE;
    SDL_Log("Dialog closed. confirmed=%d player='%s' match='%s'",
            confirmed, player_name ? player_name : "", match_name ? match_name : "");
}

// ---------------------------------------------------------------------------
// SDL3 callbacks
// ---------------------------------------------------------------------------

SDL_AppResult SDL_AppInit(void **appstate, int argc, char **argv) {
    (void)argc; (void)argv;

    if (!SDL_Init(SDL_INIT_VIDEO | SDL_INIT_GAMEPAD)) {
        SDL_Log("SDL_Init failed: %s", SDL_GetError());
        return SDL_APP_FAILURE;
    }

    AppData *app = calloc(1, sizeof(AppData));
    if (!app) return SDL_APP_FAILURE;

    if (!SDL_CreateWindowAndRenderer("SDL3 + SwiftUI Demo", 800, 500,
                                     SDL_WINDOW_RESIZABLE | SDL_WINDOW_HIGH_PIXEL_DENSITY,
                                     &app->window, &app->renderer)) {
        SDL_Log("SDL_CreateWindowAndRenderer failed: %s", SDL_GetError());
        free(app);
        return SDL_APP_FAILURE;
    }

    app->state = APP_STATE_TITLE;
    *appstate = app;
    g_app = app;

    // Initialise the Swift/SwiftUI bridge (sets up the hosting controller etc.)
    AppBridge_Init(app->window);

    SDL_Log("SDL_AppInit complete");
    return SDL_APP_CONTINUE;
}

SDL_AppResult SDL_AppEvent(void *appstate, SDL_Event *event) {
    AppData *app = (AppData *)appstate;

    // While a SwiftUI dialog is open, consume all SDL input so it never
    // reaches game logic.  UIKit / GCEventViewController handles the real
    // input routing on Apple platforms.
    if (app->state == APP_STATE_DIALOG) {
        if (event->type == SDL_EVENT_QUIT) return SDL_APP_SUCCESS;
        return SDL_APP_CONTINUE;
    }

    switch (event->type) {
        case SDL_EVENT_QUIT:
            return SDL_APP_SUCCESS;

        case SDL_EVENT_KEY_DOWN:
            if (event->key.key == SDLK_RETURN || event->key.key == SDLK_SPACE) {
                // Open the SwiftUI dialog
                app->state = APP_STATE_DIALOG;
                AppBridge_ShowDialog();
            }
            break;

        case SDL_EVENT_GAMEPAD_BUTTON_DOWN:
            // A button — open dialog
            if (event->gbutton.button == SDL_GAMEPAD_BUTTON_SOUTH) {
                app->state = APP_STATE_DIALOG;
                AppBridge_ShowDialog();
            }
            break;

        default:
            break;
    }

    return SDL_APP_CONTINUE;
}

SDL_AppResult SDL_AppIterate(void *appstate) {
    AppData *app = (AppData *)appstate;

    SDL_SetRenderDrawColor(app->renderer,
                           app->state == APP_STATE_DIALOG ? 20 : 40,
                           20, 60, 255);
    SDL_RenderClear(app->renderer);

    // TODO: draw title screen UI here

    SDL_RenderPresent(app->renderer);
    return SDL_APP_CONTINUE;
}

void SDL_AppQuit(void *appstate, SDL_AppResult result) {
    (void)result;
    AppData *app = (AppData *)appstate;
    if (!app) return;
    AppBridge_Shutdown();
    SDL_DestroyRenderer(app->renderer);
    SDL_DestroyWindow(app->window);
    free(app);
    g_app = NULL;
    SDL_Quit();
}
