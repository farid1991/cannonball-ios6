#pragma once

#include "SDL.h"

class Input {
public:
    enum presses {
        LEFT = 0,
        RIGHT = 1,
        UP = 2,
        DOWN = 3,
        ACCEL = 4,
        BRAKE = 5,
        GEAR1 = 6,
        GEAR2 = 7,
        START = 8,
        COIN = 9,
        VIEWPOINT = 10,
        PAUSE = 11,
        STEP = 12,
        TIMER = 13,
        MENU = 14,
    };

    bool keys[15];
    bool keys_old[15];

    enum limits {
        SW_LEFT = 0,
        SW_CENTRE = 1,
        SW_RIGHT = 2,
    };

    bool motor_limits[3];
    bool gamepad;
    int rumble_supported;
    int analog;
    int key_press;
    int16_t joy_button;

    int wheel, a_wheel;
    int a_accel;
    int a_brake;
    int a_motor;

    Input(void);
    ~Input(void);

    void init(int, int*, int*, const int, int*, bool*, int*);
    void open_joy();
    void close_joy();
    void handle_key_up(SDL_Keysym*);
    void handle_key_down(SDL_Keysym*);
    void handle_joy_axis(SDL_JoyAxisEvent*);
    void handle_joy_down(SDL_JoyButtonEvent*);
    void handle_joy_up(SDL_JoyButtonEvent*);
    void handle_joy_hat(SDL_JoyHatEvent*);
    void handle_controller_axis(SDL_ControllerAxisEvent*);
    void handle_controller_down(SDL_ControllerButtonEvent*);
    void handle_controller_up(SDL_ControllerButtonEvent*);
    void frame_done();
    bool is_pressed(presses p);
    bool is_pressed_clear(presses p);
    bool has_pressed(presses p);
    void reset_axis_config();
    int get_axis_config();
    void set_rumble(bool, float strength = 1.0f);

private:
    static const int CENTRE = 0x80;
};

extern Input input;
