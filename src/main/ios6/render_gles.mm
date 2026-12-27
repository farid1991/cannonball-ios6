#include "render_gles_view.hpp"
// Apple's MacTypes.h (pulled in by UIKit/AudioToolbox) has an enum constant named `shadow`,
// which collides with upstream's `namespace shadow` (video.hpp). Apple headers must come
// BEFORE this define so only upstream's identifier gets renamed.
#define shadow cb_shadow
#include "ios6_platform.hpp"
#include "sdl2/rendergles.hpp"
#include "frontend/config.hpp"
#include <cmath>
#include <cstdlib>
#include <cstring>

// ------------------------------------------------------------------------------
// RenderBase Implementation (matches djyt/cannonball renderbase.cpp)
// ------------------------------------------------------------------------------
RenderBase::RenderBase() {
    screen_pixels = nullptr;
    src_width = 320;
    src_height = 224;
    dst_width = 320;
    dst_height = 224;
    scn_width = 960;
    scn_height = 640;
    video_mode = 0;
    scanlines = 0;
    scale = 1;
    // RGBA8888 little-endian layout for glTexImage2D(GL_RGBA, GL_UNSIGNED_BYTE)
    Rshift = 0;  Gshift = 8;  Bshift = 16;
    Rmask  = 0x000000FF; Gmask = 0x0000FF00; Bmask = 0x00FF0000;
    shadow_multi = 160;
}

void RenderBase::convert_palette(uint32_t adr, uint32_t r1, uint32_t g1, uint32_t b1) {
    adr >>= 1;
    uint32_t r = r1 * 8;
    uint32_t g = g1 * 8;
    uint32_t b = b1 * 8;
    rgb[adr] = 0xFF000000u | (r << Rshift) | (g << Gshift) | (b << Bshift);

    r = r1 * shadow_multi / 31;
    g = g1 * shadow_multi / 31;
    b = b1 * shadow_multi / 31;
    rgb[adr + S16_PALETTE_ENTRIES] = 0xFF000000u | (r << Rshift) | (g << Gshift) | (b << Bshift);
}

void RenderBase::set_shadow_intensity(float f) {
    shadow_multi = (int)floorf(255.0f * f + 0.5f);
}

// ------------------------------------------------------------------------------
// CannonballGLESView (CAEAGLLayer + OpenGL ES Quad)
// ------------------------------------------------------------------------------
#ifdef CANNONBALL_GLES2
static const char *kVertexShader =
    "attribute vec4 a_pos;\n"
    "attribute vec2 a_uv;\n"
    "varying vec2 v_uv;\n"
    "void main() {\n"
    "  gl_Position = a_pos;\n"
    "  v_uv = a_uv;\n"
    "}\n";

static const char *kFragmentShader =
    "precision mediump float;\n"
    "varying vec2 v_uv;\n"
    "uniform sampler2D u_tex;\n"
    "void main() {\n"
    "  gl_FragColor = texture2D(u_tex, v_uv);\n"
    "}\n";
#endif

@implementation CannonballGLESView {
#ifdef CANNONBALL_GLES2
    GLuint _program;
    GLint _attrPos;
    GLint _attrUv;
#endif
    int _texW;
    int _texH;
}

+ (Class)layerClass {
    return [CAEAGLLayer class];
}

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.contentScaleFactor = [[UIScreen mainScreen] respondsToSelector:@selector(scale)]
            ? [UIScreen mainScreen].scale : 1.0f;
        CAEAGLLayer *eaglLayer = (CAEAGLLayer *)self.layer;
        eaglLayer.opaque = YES;
        eaglLayer.drawableProperties = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSNumber numberWithBool:NO], kEAGLDrawablePropertyRetainedBacking,
            kEAGLColorFormatRGBA8, kEAGLDrawablePropertyColorFormat, nil];

#ifdef CANNONBALL_GLES2
        self.glContext = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
#else
        self.glContext = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES1];
#endif
        [EAGLContext setCurrentContext:self.glContext];

        glGenFramebuffers(1, &_framebuffer);
        glBindFramebuffer(GL_FRAMEBUFFER, _framebuffer);

        glGenRenderbuffers(1, &_colorRenderbuffer);
        glBindRenderbuffer(GL_RENDERBUFFER, _colorRenderbuffer);
        [self.glContext renderbufferStorage:GL_RENDERBUFFER fromDrawable:eaglLayer];
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, _colorRenderbuffer);

        glGetRenderbufferParameteriv(GL_RENDERBUFFER, GL_RENDERBUFFER_WIDTH, &_backingWidth);
        glGetRenderbufferParameteriv(GL_RENDERBUFFER, GL_RENDERBUFFER_HEIGHT, &_backingHeight);

        glGenTextures(1, &_screenTexture);
        glBindTexture(GL_TEXTURE_2D, _screenTexture);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
        _texW = 0;
        _texH = 0;

#ifdef CANNONBALL_GLES2
        [self compileProgram];
#endif
    }
    return self;
}

#ifdef CANNONBALL_GLES2
- (void)compileProgram {
    GLuint vs = glCreateShader(GL_VERTEX_SHADER);
    glShaderSource(vs, 1, &kVertexShader, NULL);
    glCompileShader(vs);

    GLuint fs = glCreateShader(GL_FRAGMENT_SHADER);
    glShaderSource(fs, 1, &kFragmentShader, NULL);
    glCompileShader(fs);

    _program = glCreateProgram();
    glAttachShader(_program, vs);
    glAttachShader(_program, fs);
    glLinkProgram(_program);
    glDeleteShader(vs);
    glDeleteShader(fs);

    glUseProgram(_program);
    _attrPos = glGetAttribLocation(_program, "a_pos");
    _attrUv  = glGetAttribLocation(_program, "a_uv");
}
#endif

- (void)layoutSubviews {
    [super layoutSubviews];
    if (!self.glContext || !_colorRenderbuffer) return;
    // Re-create storage whenever the view is laid out (bounds can be portrait in viewDidLoad on iOS 6)
    [EAGLContext setCurrentContext:self.glContext];
    glBindRenderbuffer(GL_RENDERBUFFER, _colorRenderbuffer);
    [self.glContext renderbufferStorage:GL_RENDERBUFFER fromDrawable:(CAEAGLLayer *)self.layer];
    glGetRenderbufferParameteriv(GL_RENDERBUFFER, GL_RENDERBUFFER_WIDTH, &_backingWidth);
    glGetRenderbufferParameteriv(GL_RENDERBUFFER, GL_RENDERBUFFER_HEIGHT, &_backingHeight);
}

- (void)presentFramebuffer:(const uint32_t *)pixels width:(int)w height:(int)h widescreen:(bool)wide {
    if (!pixels || _backingWidth == 0 || _backingHeight == 0) return;
    [EAGLContext setCurrentContext:self.glContext];
    glBindFramebuffer(GL_FRAMEBUFFER, _framebuffer);
    glViewport(0, 0, _backingWidth, _backingHeight);
    glClearColor(0.0f, 0.0f, 0.0f, 1.0f);
    glClear(GL_COLOR_BUFFER_BIT);

    glBindTexture(GL_TEXTURE_2D, _screenTexture);
    // PowerVR SGX535/543 optimization: allocate once via glTexImage2D, stream via glTexSubImage2D
    if (_texW != w || _texH != h) {
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, w, h, 0, GL_RGBA, GL_UNSIGNED_BYTE, pixels);
        _texW = w;
        _texH = h;
    } else {
        glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, w, h, GL_RGBA, GL_UNSIGNED_BYTE, pixels);
    }

    float targetAspect = wide ? ((float)w / (float)h) : (4.0f / 3.0f);
    float screenAspect = (float)_backingWidth / (float)_backingHeight;
    float scaleX = (screenAspect > targetAspect) ? (targetAspect / screenAspect) : 1.0f;
    float scaleY = (screenAspect < targetAspect) ? (screenAspect / targetAspect) : 1.0f;

    const GLfloat verts[] = {
        -scaleX, -scaleY,
         scaleX, -scaleY,
        -scaleX,  scaleY,
         scaleX,  scaleY,
    };
    const GLfloat uvs[] = {
        0.0f, 1.0f,
        1.0f, 1.0f,
        0.0f, 0.0f,
        1.0f, 0.0f,
    };

#ifdef CANNONBALL_GLES2
    glUseProgram(_program);
    glEnableVertexAttribArray(_attrPos);
    glEnableVertexAttribArray(_attrUv);
    glVertexAttribPointer(_attrPos, 2, GL_FLOAT, GL_FALSE, 0, verts);
    glVertexAttribPointer(_attrUv, 2, GL_FLOAT, GL_FALSE, 0, uvs);
    glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
#else
    glEnable(GL_TEXTURE_2D);
    glEnableClientState(GL_VERTEX_ARRAY);
    glEnableClientState(GL_TEXTURE_COORD_ARRAY);
    glVertexPointer(2, GL_FLOAT, 0, verts);
    glTexCoordPointer(2, GL_FLOAT, 0, uvs);
    glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
#endif

    glBindRenderbuffer(GL_RENDERBUFFER, _colorRenderbuffer);
    [self.glContext presentRenderbuffer:GL_RENDERBUFFER];
}

@end

// ------------------------------------------------------------------------------
// Render Class Implementation (called by Video in src/main/video.cpp)
// ------------------------------------------------------------------------------
Render::Render() {}

Render::~Render() {
    disable();
}

bool Render::init(int src_w, int src_h, int sc, int mode, int scan) {
    src_width = src_w;
    src_height = src_h;
    scale = sc;
    video_mode = mode;
    scanlines = scan;

    delete[] screen_pixels;
    screen_pixels = new uint32_t[src_width * src_height];
    std::memset(screen_pixels, 0, src_width * src_height * sizeof(uint32_t));
    return true;
}

void Render::disable() {
    delete[] screen_pixels;
    screen_pixels = nullptr;
}

bool Render::start_frame() {
    return screen_pixels != nullptr;
}

bool Render::finalize_frame() {
    if (ios6::g_glView && screen_pixels) {
        bool wide = (config.video.widescreen != 0);
        [ios6::g_glView presentFramebuffer:screen_pixels width:src_width height:src_height widescreen:wide];
    }
    return true;
}

void Render::draw_frame(uint16_t* pixels) {
    if (!screen_pixels || !pixels) return;
    uint32_t *spix = screen_pixels;
    for (int i = 0; i < (src_width * src_height); i++) {
        *spix++ = rgb[*pixels++ & ((S16_PALETTE_ENTRIES * 2) - 1)];
    }
}
