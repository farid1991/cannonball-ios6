#pragma once

#include <string>

#ifdef __OBJC__
@class CannonballGLESView;
#endif

namespace ios6 {

struct TouchState {
    bool up;
    bool down;
    bool left;
    bool right;
    bool accel;
    bool brake;
    bool gear_toggle;
    bool start_coin;
    bool menu_press;
    float steer_analog; // -1.0f .. +1.0f
};

extern TouchState g_touch;

#ifdef __OBJC__
extern CannonballGLESView *g_glView;
#endif

// True on the main menu (D-pad layout), false during gameplay (left/right only)
bool in_menu_state();

std::string get_rom_directory();
std::string get_res_directory();
std::string get_save_directory();
std::string get_config_path();

bool init_cannonball_engine();
void step_cannonball_frame();
void shutdown_cannonball_engine();

} // namespace ios6
