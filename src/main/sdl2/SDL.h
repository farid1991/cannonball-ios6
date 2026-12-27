#pragma once

#include <stdint.h>
#include <unistd.h>

typedef uint8_t  Uint8;
typedef uint16_t Uint16;
typedef uint32_t Uint32;
typedef int16_t  Sint16;
typedef int32_t  Sint32;

typedef uint32_t SDL_AudioDeviceID;
typedef void* SDL_GLContext;
typedef void* SDL_Window;
typedef void* SDL_Joystick;
typedef void* SDL_GameController;
typedef void* SDL_Haptic;

struct SDL_Surface {
    int w;
    int h;
};

struct SDL_Keysym {
    int sym;
};

struct SDL_JoyAxisEvent { uint8_t axis; int16_t value; };
struct SDL_JoyButtonEvent { uint8_t button; };
struct SDL_JoyHatEvent { uint8_t value; };
struct SDL_ControllerAxisEvent { uint8_t axis; int16_t value; };
struct SDL_ControllerButtonEvent { uint8_t button; };

inline void SDL_Delay(Uint32 ms) {
    usleep(ms * 1000);
}
