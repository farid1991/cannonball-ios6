#include "input_touch_view.hpp"
#include "ios6_platform.hpp"
#include "sdl2/input.hpp"
#include "sdl2/timer.hpp"
#import <QuartzCore/QuartzCore.h>
#import <CoreMotion/CoreMotion.h>
#include <cstring>

// ------------------------------------------------------------------------------
// Timer Implementation (CACurrentMediaTime millisecond clock)
// ------------------------------------------------------------------------------
static int now_ms() {
    return static_cast<int>(CACurrentMediaTime() * 1000.0);
}

Timer::Timer() : startTicks(0), pausedTicks(0), paused(false), started(false) {}
void Timer::start() { started = true; paused = false; startTicks = now_ms(); }
void Timer::stop() { started = false; paused = false; }
void Timer::pause() {
    if (started && !paused) { paused = true; pausedTicks = now_ms() - startTicks; }
}
void Timer::unpause() {
    if (paused) { paused = false; startTicks = now_ms() - pausedTicks; pausedTicks = 0; }
}
int Timer::get_ticks() {
    if (started) return paused ? pausedTicks : (now_ms() - startTicks);
    return 0;
}
bool Timer::is_started() { return started; }
bool Timer::is_paused() { return paused; }

// ------------------------------------------------------------------------------
// Input Class Implementation (replaces sdl2/input.cpp)
// ------------------------------------------------------------------------------
Input input;

Input::Input(void)
    : gamepad(false), rumble_supported(0), analog(0),
      key_press(-1), joy_button(-1),
      wheel(CENTRE), a_wheel(CENTRE), a_accel(0), a_brake(0), a_motor(0) {
    std::memset(keys, 0, sizeof(keys));
    std::memset(keys_old, 0, sizeof(keys_old));
    std::memset(motor_limits, 0, sizeof(motor_limits));
}

Input::~Input(void) {}

void Input::init(int, int*, int*, const int a, int*, bool*, int*) {
    analog = a;
}

void Input::open_joy() {}
void Input::close_joy() {}
void Input::handle_key_up(SDL_Keysym*) {}
void Input::handle_key_down(SDL_Keysym*) {}
void Input::handle_joy_axis(SDL_JoyAxisEvent*) {}
void Input::handle_joy_down(SDL_JoyButtonEvent*) {}
void Input::handle_joy_up(SDL_JoyButtonEvent*) {}
void Input::handle_joy_hat(SDL_JoyHatEvent*) {}
void Input::handle_controller_axis(SDL_ControllerAxisEvent*) {}
void Input::handle_controller_down(SDL_ControllerButtonEvent*) {}
void Input::handle_controller_up(SDL_ControllerButtonEvent*) {}

void Input::frame_done() {
    std::memcpy(keys_old, keys, sizeof(keys));
}

bool Input::is_pressed(presses p) { return keys[p]; }
bool Input::is_pressed_clear(presses p) {
    bool v = keys[p];
    keys[p] = false;
    return v;
}
bool Input::has_pressed(presses p) {
    return keys[p] && !keys_old[p];
}
void Input::reset_axis_config() {}
int Input::get_axis_config() { return 0; }
void Input::set_rumble(bool, float) {}

// Single source of truth for button rectangles: used for drawing AND hit-testing.
// Index: 0 LEFT, 1 RIGHT, 2 BRAKE, 3 GAS, 4 GEAR, 5 START, 6 UP, 7 DOWN. Empty rect = hidden.
// Menu: full D-pad (UP/DOWN/LEFT/RIGHT). Gameplay: LEFT/RIGHT + GEAR.
static const int kNumZones = 8;

static void cb_touch_zones(CGSize sz, bool menu, CGRect z[8]) {
    for (int i = 0; i < kNumZones; ++i) z[i] = CGRectZero;
    z[2] = CGRectMake(sz.width - 156.0f, sz.height - 76.0f, 64.0f, 64.0f);     // BRAKE
    z[3] = CGRectMake(sz.width - 80.0f,  sz.height - 84.0f, 68.0f, 72.0f);     // GAS
    z[5] = CGRectMake(sz.width * 0.5f - 44.0f, 10.0f, 88.0f, 32.0f);           // START
    if (menu) {
        const float s = 54.0f, g = 4.0f, x0 = 12.0f;
        float rowDown = sz.height - 12.0f - s;
        float rowMid  = rowDown - s - g;
        float rowUp   = rowMid - s - g;
        z[0] = CGRectMake(x0,               rowMid,  s, s);                    // LEFT
        z[1] = CGRectMake(x0 + 2*(s + g),   rowMid,  s, s);                    // RIGHT
        z[6] = CGRectMake(x0 + (s + g),     rowUp,   s, s);                    // UP
        z[7] = CGRectMake(x0 + (s + g),     rowDown, s, s);                    // DOWN
    } else {
        z[0] = CGRectMake(12.0f, sz.height - 76.0f, 64.0f, 64.0f);             // LEFT
        z[1] = CGRectMake(84.0f, sz.height - 76.0f, 64.0f, 64.0f);             // RIGHT
        z[4] = CGRectMake(sz.width - 80.0f, sz.height - 134.0f, 68.0f, 38.0f); // GEAR
    }
}

// ------------------------------------------------------------------------------
// CannonballTouchOverlay UIView
// ------------------------------------------------------------------------------
static CannonballTouchOverlay *g_overlay = nil;
static int g_lastMenuMode = -1;

@implementation CannonballTouchOverlay {
    NSMutableSet *_activeTouches;
    CMMotionManager *_motionManager;
}

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.multipleTouchEnabled = YES;
        _activeTouches = [NSMutableSet set];
        g_overlay = self;

    }
    return self;
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGSize sz = rect.size;
    CGContextSetStrokeColorWithColor(ctx, [[UIColor colorWithWhite:1.0f alpha:0.28f] CGColor]);
    CGContextSetFillColorWithColor(ctx, [[UIColor colorWithWhite:0.0f alpha:0.18f] CGColor]);
    CGContextSetLineWidth(ctx, 1.5f);

    CGRect zones[8];
    cb_touch_zones(sz, ios6::in_menu_state(), zones);
    const char *labels[] = {"<", ">", "BRK", "GAS", "GEAR", "START", "^", "v"};
    UIFont *font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:11.0f];
    [[UIColor colorWithWhite:1.0f alpha:0.55f] set];

    for (int i = 0; i < kNumZones; ++i) {
        if (CGRectIsEmpty(zones[i])) continue;
        UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:zones[i] cornerRadius:8.0f];
        CGContextAddPath(ctx, p.CGPath);
        CGContextDrawPath(ctx, kCGPathFillStroke);
        NSString *txt = [NSString stringWithUTF8String:labels[i]];
        CGSize ts = [txt sizeWithFont:font];
        [txt drawAtPoint:CGPointMake(CGRectGetMidX(zones[i]) - ts.width * 0.5f,
                                     CGRectGetMidY(zones[i]) - ts.height * 0.5f)
                withFont:font];
    }
}

- (void)recomputeTouchZones {
    ios6::g_touch.up = false;
    ios6::g_touch.down = false;
    ios6::g_touch.left = false;
    ios6::g_touch.right = false;
    ios6::g_touch.accel = false;
    ios6::g_touch.brake = false;
    ios6::g_touch.gear_toggle = false;
    ios6::g_touch.start_coin = false;
    ios6::g_touch.menu_press = false;

    CGSize sz = self.bounds.size;
    bool menu = ios6::in_menu_state();
    CGRect z[8];
    cb_touch_zones(sz, menu, z);

    for (UITouch *touch in _activeTouches) {
        CGPoint p = [touch locationInView:self];
        if (p.y < sz.height * 0.16f && p.x < sz.width * 0.20f) {
            ios6::g_touch.menu_press = true;   // invisible MENU corner (top-left)
            continue;
        }
        // Hit-test the same rectangles that are drawn (D-pad cells are small, so use a tighter margin there)
        static const int order[8] = {5, 4, 3, 2, 6, 7, 0, 1}; // START, GEAR, GAS, BRAKE, UP, DOWN, LEFT, RIGHT
        for (int n = 0; n < 8; ++n) {
            int i = order[n];
            if (CGRectIsEmpty(z[i])) continue;
            float margin = (menu && (i == 0 || i == 1 || i == 6 || i == 7)) ? 2.0f : 10.0f;
            if (!CGRectContainsPoint(CGRectInset(z[i], -margin, -margin), p)) continue;
            switch (i) {
                case 0: ios6::g_touch.left = true; break;
                case 1: ios6::g_touch.right = true; break;
                case 2: ios6::g_touch.brake = true; break;
                case 3: ios6::g_touch.accel = true; break;
                case 4: ios6::g_touch.gear_toggle = true; break;
                case 5: ios6::g_touch.start_coin = true; break;
                case 6: ios6::g_touch.up = true; break;
                case 7: ios6::g_touch.down = true; break;
            }
            break;
        }
    }
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
    [_activeTouches unionSet:touches];
    [self recomputeTouchZones];
}

- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event {
    [self recomputeTouchZones];
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
    [_activeTouches minusSet:touches];
    [self recomputeTouchZones];
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {
    [_activeTouches minusSet:touches];
    [self recomputeTouchZones];
}

@end

namespace ios6 {

void poll_touch_inputs() {
    // Redraw the pad and re-evaluate held touches whenever we switch between menu and gameplay
    int menu = in_menu_state() ? 1 : 0;
    if (g_overlay && menu != g_lastMenuMode) {
        g_lastMenuMode = menu;
        [g_overlay setNeedsDisplay];
        [g_overlay recomputeTouchZones];
    }

    input.keys[Input::UP]    = g_touch.up;
    input.keys[Input::DOWN]  = g_touch.down;
    input.keys[Input::LEFT]  = g_touch.left;
    input.keys[Input::RIGHT] = g_touch.right;
    input.keys[Input::ACCEL] = g_touch.accel;
    input.keys[Input::BRAKE] = g_touch.brake;
    input.keys[Input::GEAR1] = g_touch.gear_toggle;
    input.keys[Input::START] = g_touch.start_coin;
    input.keys[Input::COIN]  = g_touch.start_coin;
    input.keys[Input::MENU]  = g_touch.menu_press;
}

} // namespace ios6
