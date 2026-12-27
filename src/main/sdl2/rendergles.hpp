#pragma once

#include "renderbase.hpp"

class Render : public RenderBase {
public:
    Render();
    ~Render() override;

    bool init(int src_width, int src_height,
              int scale,
              int video_mode,
              int scanlines) override;
    void disable() override;
    bool start_frame() override;
    bool finalize_frame() override;
    void draw_frame(uint16_t* pixels) override;

    bool supports_window() override { return false; }
    bool supports_vsync() override { return true; }
};
