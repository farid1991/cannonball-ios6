#pragma once

#include <AudioToolbox/AudioToolbox.h>
#include <cstdint>

namespace ios6 {

class CannonballAudio {
public:
    CannonballAudio();
    ~CannonballAudio();

    bool init();
    void stop();
    void fill_buffer(int16_t *out, uint32_t frames);

private:
    AudioQueueRef queue_;
    AudioQueueBufferRef buffers_[3];
    bool running_;
};

} // namespace ios6
