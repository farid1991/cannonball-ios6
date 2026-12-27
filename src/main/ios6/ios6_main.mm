#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#ifdef CANNONBALL_GLES2
#import <OpenGLES/ES2/gl.h>
#else
#import <OpenGLES/ES1/gl.h>
#endif
#include <sys/stat.h>
#include <stdio.h>
#include <unistd.h>
#include <errno.h>
#include <string.h>
#include <zlib.h>

// Apple's MacTypes.h (pulled in by UIKit/AudioToolbox) has an enum constant named `shadow`,
// which collides with upstream's `namespace shadow` (video.hpp). Apple headers must come
// BEFORE this define so only upstream's identifier gets renamed.
#define shadow cb_shadow

#include "ios6_platform.hpp"
#include "render_gles_view.hpp"
#include "input_touch_view.hpp"

#include "main.hpp"
#include "romloader.hpp"
#include "trackloader.hpp"
#include "video.hpp"
#include "sdl2/input.hpp"
#include "sdl2/timer.hpp"
#include "engine/outrun.hpp"
#include "engine/oinputs.hpp"
#include "engine/ooutputs.hpp"
#include "engine/omusic.hpp"
#include "engine/audio/osoundint.hpp"
#include "frontend/config.hpp"
#include "frontend/menu.hpp"

// ------------------------------------------------------------------------------
// Cannonball Shared Globals (normally in desktop main.cpp)
// ------------------------------------------------------------------------------
using namespace cannonball;

int    cannonball::state       = STATE_BOOT;
double cannonball::frame_ms    = 0;
int    cannonball::frame       = 0;
bool   cannonball::tick_frame  = true;
int    cannonball::fps_counter = 0;

Audio cannonball::audio;
static Menu *g_menu = nullptr;
static bool g_pause_engine = false;

namespace ios6 {

TouchState g_touch = {}; // zero-initialize every field
CannonballGLESView *g_glView = nil;
static bool g_engineReady = false;

static NSString *ios6_documents_dir() {
    // ROMs, config.xml and hiscores.xml all live here. The app creates the folder itself on first launch
    // (as user "mobile"), so it stays writable for saves and for copying ROMs in over SFTP/iFile.
    NSString *dir = @"/var/mobile/Documents/Cannonball";
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

std::string get_rom_directory() {
    // ROMs bundled into the app (build_ios6.sh --with-roms) take priority; otherwise use the user folder
    NSString *bundled = [[[NSBundle mainBundle] bundlePath] stringByAppendingPathComponent:@"roms"];
    NSArray *items = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:bundled error:nil];
    if ([items count] > 0) {
        return std::string([bundled UTF8String]) + "/";
    }
    return std::string([ios6_documents_dir() UTF8String]) + "/";
}

std::string get_res_directory() {
    NSString *resPath = [[[NSBundle mainBundle] bundlePath] stringByAppendingPathComponent:@"res"];
    return std::string([resPath UTF8String]) + "/";
}

std::string get_save_directory() {
    return std::string([ios6_documents_dir() UTF8String]) + "/";
}

std::string get_config_path() {
    // The bundled res/config.xml is read-only for user "mobile", so config.save() would fail on it.
    // Seed a writable copy in the user folder on first run and always use that one.
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *userCfg = [ios6_documents_dir() stringByAppendingPathComponent:@"config.xml"];
    if (![fm fileExistsAtPath:userCfg]) {
        NSString *bundleCfg = [NSString stringWithUTF8String:(get_res_directory() + "config.xml").c_str()];
        [fm copyItemAtPath:bundleCfg toPath:userCfg error:nil];
    }
    if ([fm fileExistsAtPath:userCfg]) {
        return std::string([userCfg UTF8String]);
    }
    return get_res_directory() + "config.xml";
}

bool in_menu_state() {
    return state == STATE_MENU || state == STATE_INIT_MENU || state == STATE_BOOT;
}

static std::string g_initError;

// Upstream prints ROM errors with cout/printf. Send them (and a listing of the ROM folder) to log.txt
// so a failed load can be diagnosed on the device.
static void ios6_start_logging() {
    std::string path = get_save_directory() + "log.txt";
    if (freopen(path.c_str(), "w", stdout)) {
        dup2(fileno(stdout), fileno(stderr));
        setvbuf(stdout, NULL, _IONBF, 0);
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = [NSString stringWithUTF8String:get_rom_directory().c_str()];
    NSArray *files = [fm contentsOfDirectoryAtPath:dir error:nil];
    printf("Cannonball iOS6 log\nROM dir: %s\nFiles found: %lu\n",
           get_rom_directory().c_str(), (unsigned long)[files count]);
    // Per file: can the app (user "mobile") open it, and what is its CRC32? Upstream matches ROMs by CRC32,
    // so compare these values with the "crc32:" values in the "Unable to locate rom" lines below.
    for (NSString *f in files) {
        NSString *full = [dir stringByAppendingPathComponent:f];
        struct stat st;
        if (stat([full UTF8String], &st) != 0) {
            printf("  %s: stat failed (%s)\n", [f UTF8String], strerror(errno));
            continue;
        }
        FILE *fp = fopen([full UTF8String], "rb");
        if (!fp) {
            printf("  %s size=%lld mode=%o uid=%d OPEN FAILED: %s\n", [f UTF8String],
                   (long long)st.st_size, (unsigned)(st.st_mode & 0777), (int)st.st_uid, strerror(errno));
            continue;
        }
        uLong crc = crc32(0L, Z_NULL, 0);
        unsigned char buf[8192];
        size_t n;
        unsigned long long total = 0;
        while ((n = fread(buf, 1, sizeof(buf), fp)) > 0) {
            crc = crc32(crc, buf, (uInt)n);
            total += n;
        }
        fclose(fp);
        printf("  %s size=%lld read=%llu mode=%o uid=%d crc32=0x%lx\n", [f UTF8String],
               (long long)st.st_size, total, (unsigned)(st.st_mode & 0777), (int)st.st_uid, (unsigned long)crc);
    }
}

static std::string ios6_log_tail(NSUInteger maxChars) {
    NSString *path = [NSString stringWithUTF8String:(get_save_directory() + "log.txt").c_str()];
    NSString *log = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
    if (!log) return "";
    if ([log length] > maxChars) log = [log substringFromIndex:[log length] - maxChars];
    return std::string([log UTF8String]);
}

bool init_cannonball_engine() {
    ios6_start_logging();
    config.set_config_file(get_config_path());
    config.load();
    config.data.rom_path  = get_rom_directory();
    config.data.res_path  = get_res_directory();
    config.data.save_path = get_save_directory();

    if (!roms.load_revb_roms(config.sound.fix_samples != 0)) {
        NSLog(@"[Cannonball] Missing OutRun Rev B ROMs in: %s", config.data.rom_path.c_str());
        g_initError = "OutRun Rev B ROMs could not be loaded.";
        return false;
    }

    omusic.load_widescreen_map(config.data.res_path);
    config.set_fps(config.video.fps);

    if (!video.init(&roms, &config.video)) {
        NSLog(@"[Cannonball] Video initialization failed");
        g_initError = "Video initialization failed.";
        return false;
    }

    audio.init();
    state = config.menu.enabled ? STATE_INIT_MENU : STATE_INIT_GAME;

    input.init(config.controls.pad_id,
               config.controls.keyconfig, config.controls.padconfig,
               config.controls.analog, config.controls.axis,
               config.controls.invert, config.controls.asettings);

    g_menu = new Menu();
    g_menu->populate();
    g_engineReady = true;
    return true;
}

static volatile bool g_appActive = true;

void step_cannonball_frame() {
    if (state == STATE_QUIT) {
        // iOS apps don't close themselves: stop the engine, go back to the Home screen, then exit.
        static bool quitting = false;
        if (!quitting) {
            quitting = true;
            shutdown_cannonball_engine();
            [[UIApplication sharedApplication] performSelector:@selector(suspend)];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{ exit(0); });
        }
        return;
    }
    if (!g_engineReady || !g_appActive) return;

    frame++;
    if (config.fps == 60)
        tick_frame = (frame & 1) != 0;
    else if (config.fps == 120)
        tick_frame = (frame & 3) == 1;
    else
        tick_frame = true;

    ios6::poll_touch_inputs();

    if (tick_frame) {
        oinputs.tick();
        oinputs.do_gear();
    }

    switch (state) {
        case STATE_GAME:
            if (tick_frame) {
                if (input.has_pressed(Input::TIMER)) outrun.freeze_timer = !outrun.freeze_timer;
                if (input.has_pressed(Input::PAUSE)) g_pause_engine = !g_pause_engine;
                if (input.has_pressed(Input::MENU))  state = STATE_INIT_MENU;
            }
            if (!g_pause_engine || input.has_pressed(Input::STEP)) {
                outrun.tick(tick_frame);
                if (tick_frame) input.frame_done();
                osoundint.tick();
            } else if (tick_frame) {
                input.frame_done();
            }
            break;

        case STATE_INIT_GAME:
            if (config.engine.jap && !roms.load_japanese_roms()) {
                state = STATE_QUIT;
            } else {
                tick_frame = true;
                g_pause_engine = false;
                outrun.init();
                state = STATE_GAME;
            }
            break;

        case STATE_MENU:
            g_menu->tick();
            input.frame_done();
            osoundint.tick();
            break;

        case STATE_INIT_MENU:
            oinputs.init();
            outrun.outputs->init();
            g_menu->init();
            state = STATE_MENU;
            break;
    }

    video.prepare_frame();
    video.render_frame();
    audio.tick();
}

void shutdown_cannonball_engine() {
    if (!g_engineReady) return;
    g_engineReady = false;
    audio.stop_audio();
    delete g_menu;
    g_menu = nullptr;
}

} // namespace ios6

@interface CannonballViewController : UIViewController
@property (nonatomic, strong) CADisplayLink *displayLink;
@property (nonatomic, strong) CannonballTouchOverlay *touchOverlay;
@end

@implementation CannonballViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.view.multipleTouchEnabled = YES;

    CGRect bounds = self.view.bounds;
    ios6::g_glView = [[CannonballGLESView alloc] initWithFrame:bounds];
    ios6::g_glView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:ios6::g_glView];

    self.touchOverlay = [[CannonballTouchOverlay alloc] initWithFrame:bounds];
    self.touchOverlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.touchOverlay];

    if (!ios6::init_cannonball_engine()) {
        [self showRomMissingBanner];
        return;
    }

    self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(onDisplayTick:)];
    self.displayLink.frameInterval = (config.fps == 30) ? 2 : 1; // 30fps mode -> 30Hz link
    [self.displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSDefaultRunLoopMode];
}

- (void)onDisplayTick:(CADisplayLink *)sender {
    if (ios6::g_appActive) {
        ios6::step_cannonball_frame();
    }
}

- (void)setPausedForBackground:(BOOL)paused {
    ios6::g_appActive = !paused;
    self.displayLink.paused = paused;
    if (paused) {
        glFinish();
        cannonball::audio.stop_audio();
    } else if (ios6::g_engineReady) {
        cannonball::audio.init();
    }
}

- (void)showRomMissingBanner {
    // The GL surface is never drawn without ROMs (it shows as a white square) and would hide the text.
    ios6::g_glView.hidden = YES;
    self.touchOverlay.hidden = YES;
    self.view.backgroundColor = [UIColor blackColor];

    UILabel *label = [[UILabel alloc] initWithFrame:CGRectInset(self.view.bounds, 24, 24)];
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    label.backgroundColor = [UIColor clearColor];
    label.numberOfLines = 0;
    label.textAlignment = NSTextAlignmentCenter;
    label.textColor = [UIColor whiteColor];
    label.font = [UIFont fontWithName:@"HelveticaNeue" size:12.0f];
    std::string tail = ios6::ios6_log_tail(700);
    label.text = [NSString stringWithFormat:@"%s\n\nCopy the unzipped OutRun Rev B ROM files to:\n%s\n\n--- log.txt ---\n%s",
                  ios6::g_initError.c_str(), ios6::get_rom_directory().c_str(), tail.c_str()];
    [self.view addSubview:label];
}

- (BOOL)shouldAutorotate { return YES; }
- (NSUInteger)supportedInterfaceOrientations { return UIInterfaceOrientationMaskLandscape; }
- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)interfaceOrientation {
    return UIInterfaceOrientationIsLandscape(interfaceOrientation);
}

- (void)dealloc {
    [self.displayLink invalidate];
    ios6::shutdown_cannonball_engine();
}

@end

@interface CannonballAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) CannonballViewController *rootVC;
@end

@implementation CannonballAppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    [[UIApplication sharedApplication] setStatusBarHidden:YES withAnimation:UIStatusBarAnimationNone];
    [[UIApplication sharedApplication] setIdleTimerDisabled:YES];

    self.window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    self.rootVC = [[CannonballViewController alloc] init];
    self.window.rootViewController = self.rootVC;
    [self.window makeKeyAndVisible];
    return YES;
}

- (void)applicationWillResignActive:(UIApplication *)application {
    [self.rootVC setPausedForBackground:YES];
}

- (void)applicationDidEnterBackground:(UIApplication *)application {
    [self.rootVC setPausedForBackground:YES];
}

- (void)applicationDidBecomeActive:(UIApplication *)application {
    [self.rootVC setPausedForBackground:NO];
}

- (void)applicationWillTerminate:(UIApplication *)application {
    ios6::shutdown_cannonball_engine();
}

@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([CannonballAppDelegate class]));
    }
}
