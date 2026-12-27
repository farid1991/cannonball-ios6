#pragma once

#include "../stdint.hpp"
#include "../globals.hpp"
#include "SDL.h"

class RenderBase {
public:
    RenderBase();
    virtual ~RenderBase() {}

    virtual bool init(int src_width, int src_height,
                      int scale,
                      int video_mode,
                      int scanlines) = 0;
    virtual void disable() = 0;
    virtual bool start_frame() = 0;
    virtual bool finalize_frame() = 0;
    virtual void draw_frame(uint16_t* pixels) = 0;

    void convert_palette(uint32_t adr, uint32_t r1, uint32_t g1, uint32_t b1);
    void set_shadow_intensity(float f);

    virtual bool supports_window() { return false; }
    virtual bool supports_vsync() { return true; }

protected:
    uint32_t rgb[S16_PALETTE_ENTRIES * 2];
    uint32_t* screen_pixels;

    int src_width, src_height;
    int dst_width, dst_height;
    int scn_width, scn_height;
    int video_mode;
    int scanlines;
    int scale;

    uint8_t  Rshift, Gshift, Bshift;
    uint32_t Rmask, Gmask, Bmask;
    int shadow_multi;
};
