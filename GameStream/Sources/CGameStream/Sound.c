#include "CGameStream.h"
#include <AudioToolbox/AudioToolbox.h>
#include <TargetConditionals.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>

// It holds 170 ms, for a device that plays up to 4,096 frames at a time.
// Playing begins 10 ms behind what has come, and stays 10 to 30 ms behind.
enum { capacity = 8192, lead = 480, channels = 2, frameBytes = channels * sizeof(int16_t) };

struct GSSound {
    AudioUnit unit;
    atomic_bool isOpen;
    // They only grow, and wrap around together: the capacity is a power of
    // two. The writer owns the first, and the reader the second.
    atomic_uint written;
    atomic_uint read;
    // The reader's: whether the last read had all it asked for.
    bool isFlowing;
    int16_t samples[capacity * channels];
};

GSSound *GSSoundCreate(void) {
    return calloc(1, sizeof(GSSound));
}

void GSSoundDestroy(GSSound *sound) {
    if (!sound) return;
    GSSoundStop(sound);
    free(sound);
}

void GSSoundWrite(GSSound *sound, const int16_t *samples, uint32_t frames) {
    if (!atomic_load_explicit(&sound->isOpen, memory_order_acquire)) return;
    uint32_t written = atomic_load_explicit(&sound->written, memory_order_relaxed);
    uint32_t read = atomic_load_explicit(&sound->read, memory_order_acquire);
    if (frames > capacity || written - read > capacity - frames) return;
    uint32_t slot = written & (capacity - 1);
    uint32_t first = frames < capacity - slot ? frames : capacity - slot;
    memcpy(sound->samples + slot * channels, samples, first * frameBytes);
    memcpy(sound->samples, samples + first * channels, (frames - first) * frameBytes);
    atomic_store_explicit(&sound->written, written + frames, memory_order_release);
}

uint32_t GSSoundRead(GSSound *sound, int16_t *samples, uint32_t frames) {
    uint32_t read = atomic_load_explicit(&sound->read, memory_order_relaxed);
    uint32_t written = atomic_load_explicit(&sound->written, memory_order_acquire);
    uint32_t available = written - read;
    if (!sound->isFlowing && available < frames + lead && available < capacity / 2) {
        memset(samples, 0, frames * frameBytes);
        return 0;
    }
    // Sound that fell behind the picture catches up.
    if (available > frames + 3 * lead) {
        available = frames + lead;
        read = written - available;
    }
    uint32_t count = frames < available ? frames : available;
    uint32_t slot = read & (capacity - 1);
    uint32_t first = count < capacity - slot ? count : capacity - slot;
    memcpy(samples, sound->samples + slot * channels, first * frameBytes);
    memcpy(samples + first * channels, sound->samples, (count - first) * frameBytes);
    memset(samples + count * channels, 0, (frames - count) * frameBytes);
    sound->isFlowing = count == frames;
    atomic_store_explicit(&sound->read, read + count, memory_order_release);
    return count;
}

void GSSoundSetOpen(GSSound *sound, bool isOpen) {
    // Leave out what came before. The writer may be at work, so only the
    // reader's end moves.
    atomic_store_explicit(&sound->read, atomic_load_explicit(&sound->written, memory_order_acquire), memory_order_release);
    sound->isFlowing = false;
    atomic_store_explicit(&sound->isOpen, isOpen, memory_order_release);
}

static OSStatus render(void *context, AudioUnitRenderActionFlags *flags, const AudioTimeStamp *time, UInt32 bus,
                       UInt32 frames, AudioBufferList *buffers) {
    if (!buffers || buffers->mNumberBuffers != 1 || !buffers->mBuffers[0].mData ||
        frames > buffers->mBuffers[0].mDataByteSize / frameBytes) return kAudio_ParamError;
    if (!GSSoundRead(context, buffers->mBuffers[0].mData, frames)) *flags |= kAudioUnitRenderAction_OutputIsSilence;
    return noErr;
}

bool GSSoundStart(GSSound *sound) {
    GSSoundStop(sound);
    AudioComponentDescription description = {
        .componentType = kAudioUnitType_Output,
#if TARGET_OS_IPHONE
        .componentSubType = kAudioUnitSubType_RemoteIO,
#else
        .componentSubType = kAudioUnitSubType_DefaultOutput,
#endif
        .componentManufacturer = kAudioUnitManufacturer_Apple
    };
    AudioStreamBasicDescription format = {
        .mSampleRate = 48000, .mFormatID = kAudioFormatLinearPCM,
        .mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
        .mBytesPerPacket = frameBytes, .mFramesPerPacket = 1, .mBytesPerFrame = frameBytes,
        .mChannelsPerFrame = channels, .mBitsPerChannel = 16
    };
    AURenderCallbackStruct callback = {render, sound};
    AudioComponent component = AudioComponentFindNext(NULL, &description);
    if (!component || AudioComponentInstanceNew(component, &sound->unit) != noErr) {
        sound->unit = NULL;
        return false;
    }
    GSSoundSetOpen(sound, true);
    if (AudioUnitSetProperty(sound->unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0,
                             &format, sizeof(format)) != noErr ||
        AudioUnitSetProperty(sound->unit, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0,
                             &callback, sizeof(callback)) != noErr ||
        AudioUnitInitialize(sound->unit) != noErr || AudioOutputUnitStart(sound->unit) != noErr) {
        GSSoundStop(sound);
        return false;
    }
    return true;
}

void GSSoundStop(GSSound *sound) {
    if (sound->unit) {
        AudioOutputUnitStop(sound->unit);
        AudioUnitUninitialize(sound->unit);
        AudioComponentInstanceDispose(sound->unit);
        sound->unit = NULL;
    }
    GSSoundSetOpen(sound, false);
}
