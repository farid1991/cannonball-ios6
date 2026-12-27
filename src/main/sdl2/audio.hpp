#pragma once

#include "../globals.hpp"
#include "SDL.h"

#ifdef COMPILE_SOUND_CODE
struct wav_t {
    uint8_t loaded;
    int16_t *data;
    uint32_t pos;
    uint32_t length;
};

class Audio {
public:
    Audio();
    ~Audio();

    void init();
    void tick();
    void start_audio();
    void stop_audio();
    double adjust_speed();
    void load_wav(const char* filename);
    void clear_wav();

private:
    bool sound_enabled;
    static const uint32_t CHANNELS = 2;
    static const uint32_t BITS = 16;
    static const uint32_t SAMPLES = 1024;
    uint16_t* mix_buffer;
    wav_t wavfile;
    void clear_buffers();
};
#else
class Audio {
public:
    bool sound_enabled = false;
    Audio() {}
    ~Audio() {}
    void init() {}
    void tick() {}
    void start_audio() {}
    void stop_audio() {}
    double adjust_speed() { return 1.0; }
    void load_wav(const char*) {}
    void clear_wav() {}
};
#endif
