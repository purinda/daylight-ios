#pragma once

// The parts of the client that only C can be: a log callback with variable
// arguments.

/// Stops the streaming library writing its log to stdout, which would name
/// computers and addresses. Call it before anything else in the library.
void GSDiscardLogs(void);
