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

#include <stdint.h>

@interface CannonballGLESView : UIView
@property (nonatomic, strong) EAGLContext *glContext;
@property (nonatomic, assign) GLuint framebuffer;
@property (nonatomic, assign) GLuint colorRenderbuffer;
@property (nonatomic, assign) GLuint screenTexture;
@property (nonatomic, assign) GLint backingWidth;
@property (nonatomic, assign) GLint backingHeight;
- (void)presentFramebuffer:(const uint32_t *)pixels width:(int)w height:(int)h widescreen:(bool)wide;
@end
