#include "CGameStream.h"

// From the library's Limelight.h, which a C target can't include from the
// binary target.
typedef void (*LiLogMessage)(const char *format, ...);
void LiSetLoggingCallback(LiLogMessage callback);

static void discard(const char *format, ...) {}

void GSDiscardLogs(void) {
    LiSetLoggingCallback(discard);
}
