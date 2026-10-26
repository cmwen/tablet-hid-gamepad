#include "needle/needle.h"
/* Force retention of the upstream exported C ABI in the shared library. */
void* gamepad_needle_anchor(void) { return (void*)&needle_load; }
