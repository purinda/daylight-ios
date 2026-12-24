#pragma once

#include <stdbool.h>
#include <stdint.h>

// The parts of the client that only C can be: a log callback with variable
// arguments, and what runs on the thread that plays sound, which may never
// wait or allocate.

/// Stops the streaming library writing its log to stdout, which would name
/// computers and addresses. Call it before anything else in the library.
void GSDiscardLogs(void);

/// Decoded sound on its way to the speaker: 48 kHz stereo, in 16 bits. One
/// thread writes while another reads.
typedef struct GSSound GSSound;

GSSound *GSSoundCreate(void);
/// Stops it first. Nobody may be writing.
void GSSoundDestroy(GSSound *sound);
/// Adds `frames` frames, or drops them if nothing plays or there's no room.
void GSSoundWrite(GSSound *sound, const int16_t *samples, uint32_t frames);
/// Takes `frames` frames, with silence for those there aren't. Returns how
/// many there were.
uint32_t GSSoundRead(GSSound *sound, int16_t *samples, uint32_t frames);

// These three may not run at the same time as one another.

/// Takes what is written from now on, or drops it. Nobody may be reading.
void GSSoundSetOpen(GSSound *sound, bool isOpen);
/// Plays through the device's own output, with what is written from now on.
bool GSSoundStart(GSSound *sound);
/// Returns once nothing reads any more.
void GSSoundStop(GSSound *sound);
