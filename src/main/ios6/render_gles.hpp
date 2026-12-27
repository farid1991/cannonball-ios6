#pragma once

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#ifdef CANNONBALL_GLES2
#import <OpenGLES/ES2/gl.h>
#import <OpenGLES/ES2/glext.h>
#else
#import <OpenGLES/ES1/gl.h>
#import <OpenGLES/ES1/glext.h>
#endif

#include "stdint.hpp"

@interface CannonballGLESView : UIView
@property (nonatomic, strong) EAGLContext *glContext;
@property (nonatomic, assign) GLuint framebuffer;
@property (nonatomic, assign) GLuint colorRenderbuffer;
@property (nonatomic, assign) GLuint screenTexture;
@property (nonatomic, assign) GLint backingWidth;
@property (nonatomic, assign) GLint backingHeight;
- (void)presentFramebuffer:(const uint32_t *)pixels width:(int)w height:(int)h widescreen:(bool)wide;
@end

class RenderGLES {
public:
    RenderGLES(CannonballGLESView *view, int backingW, int backingH);
    ~RenderGLES();

    bool init(int src_width, int src_height, int scale, int video_mode, int scanlines);
    void disable();
    bool start_frame();
    bool finalize_frame();
    void draw_frame(uint16_t *pixels);
    void convert_palette(uint32_t *rgb, uint32_t *screen_pixels, int count);

private:
    CannonballGLESView *view_;
    int src_w_;
    int src_h_;
    uint32_t *rgba_buffer_;
    bool widescreen_;
};
