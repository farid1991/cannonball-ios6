#import <AudioToolbox/AudioToolbox.h>
#import <AVFoundation/AVFoundation.h>
// Apple's MacTypes.h (pulled in by UIKit/AudioToolbox) has an enum constant named `shadow`,
// which collides with upstream's `namespace shadow` (video.hpp). Apple headers must come
// BEFORE this define so only upstream's identifier gets renamed.
#define shadow cb_shadow
#include "sdl2/audio.hpp"
#include "frontend/config.hpp"
#include "engine/audio/osoundint.hpp"
#include <algorithm>
#include <libkern/OSAtomic.h>
#include <cstring>

#ifdef COMPILE_SOUND_CODE

static const int kRingCapacity = 32768; // stereo int16 samples
static int16_t g_ring[kRingCapacity];
static volatile int g_writePos = 0;
static volatile int g_readPos = 0;
static AudioQueueRef g_queue = nullptr;
static AudioQueueBufferRef g_buffers[3] = {nullptr, nullptr, nullptr};

static int ring_available() {
    int diff = g_writePos - g_readPos;
    if (diff < 0) diff += kRingCapacity;
    return diff;
}

static void AudioQueueOutCallback(void *userData, AudioQueueRef aq, AudioQueueBufferRef buf) {
    const int samples = 1024 * 2;
    int16_t *out = static_cast<int16_t *>(buf->mAudioData);
    int avail = ring_available();
    OSMemoryBarrier(); // see samples written before g_writePos was published
    int toCopy = std::min(avail, samples);

    int rpos = g_readPos;
    for (int i = 0; i < toCopy; ++i) {
        out[i] = g_ring[rpos];
        rpos = (rpos + 1) % kRingCapacity;
    }
    OSMemoryBarrier();
    g_readPos = rpos;
    if (toCopy < samples) {
        std::memset(out + toCopy, 0, (samples - toCopy) * sizeof(int16_t));
    }

    buf->mAudioDataByteSize = samples * sizeof(int16_t);
    AudioQueueEnqueueBuffer(aq, buf, 0, NULL);
}

Audio::Audio() : sound_enabled(false), mix_buffer(nullptr) {
    std::memset(&wavfile, 0, sizeof(wavfile));
}

Audio::~Audio() {
    stop_audio();
}

void Audio::init() {
    if (config.sound.enabled) {
        start_audio();
    }
}

void Audio::start_audio() {
    if (sound_enabled) return;

    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setCategory:AVAudioSessionCategorySoloAmbient error:nil];
    [session setActive:YES error:nil];

    AudioStreamBasicDescription fmt = {};
    fmt.mSampleRate = config.sound.rate > 0 ? config.sound.rate : 44100;
    fmt.mFormatID = kAudioFormatLinearPCM;
    fmt.mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked;
    fmt.mBytesPerPacket = 4;
    fmt.mFramesPerPacket = 1;
    fmt.mBytesPerFrame = 4;
    fmt.mChannelsPerFrame = CHANNELS;
    fmt.mBitsPerChannel = BITS;

    if (AudioQueueNewOutput(&fmt, AudioQueueOutCallback, nullptr, NULL, NULL, 0, &g_queue) != noErr) {
        return;
    }

    const UInt32 byteSize = SAMPLES * CHANNELS * sizeof(int16_t);
    for (int i = 0; i < 3; ++i) {
        AudioQueueAllocateBuffer(g_queue, byteSize, &g_buffers[i]);
        std::memset(g_buffers[i]->mAudioData, 0, byteSize);
        g_buffers[i]->mAudioDataByteSize = byteSize;
        AudioQueueEnqueueBuffer(g_queue, g_buffers[i], 0, NULL);
    }

    uint16_t bufSize = (config.sound.rate / std::max(1, config.fps)) * CHANNELS;
    mix_buffer = new uint16_t[bufSize];
    clear_buffers();
    clear_wav();

    AudioQueueStart(g_queue, NULL);
    sound_enabled = true;
}

void Audio::clear_buffers() {
    g_writePos = 0;
    g_readPos = 0;
    std::memset(g_ring, 0, sizeof(g_ring));
}

void Audio::stop_audio() {
    if (!sound_enabled) return;
    sound_enabled = false;
    if (g_queue) {
        AudioQueueStop(g_queue, true);
        AudioQueueDispose(g_queue, true);
        g_queue = nullptr;
    }
    delete[] mix_buffer;
    mix_buffer = nullptr;
    clear_wav();
}

void Audio::tick() {
    if (!sound_enabled) return;

    osoundint.pcm->stream_update();
    osoundint.ym->stream_update();

    int16_t *pcm_buffer = osoundint.pcm->get_buffer();
    int16_t *ym_buffer  = osoundint.ym->get_buffer();
    int16_t *wav_buffer = wavfile.data;
    int samples_written = osoundint.pcm->buffer_size;

    // Drop samples instead of lapping the reader when the ring is full
    int freeSpace = kRingCapacity - ring_available() - 1;
    if (samples_written > freeSpace) samples_written = freeSpace;

    int wpos = g_writePos;
    for (int i = 0; i < samples_written; ++i) {
        int32_t mix_data = pcm_buffer[i] + ym_buffer[i];
        if (wav_buffer && wavfile.length > 0) {
            mix_data += wav_buffer[wavfile.pos];
            if (++wavfile.pos >= wavfile.length) wavfile.pos = 0;
        }
        if (mix_data > INT16_MAX) mix_data = INT16_MAX;
        else if (mix_data < INT16_MIN) mix_data = INT16_MIN;

        g_ring[wpos] = static_cast<int16_t>(mix_data);
        wpos = (wpos + 1) % kRingCapacity;
    }
    OSMemoryBarrier(); // publish samples before the write position
    g_writePos = wpos;
}

double Audio::adjust_speed() {
    return 1.0;
}

void Audio::load_wav(const char* filename) {
    clear_wav();
}

void Audio::clear_wav() {
    if (wavfile.loaded && wavfile.data) {
        delete[] wavfile.data;
    }
    wavfile.loaded = 0;
    wavfile.data = nullptr;
    wavfile.pos = 0;
    wavfile.length = 0;
}

#endif
