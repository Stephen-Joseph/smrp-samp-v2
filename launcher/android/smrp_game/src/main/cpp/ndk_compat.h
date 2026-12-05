#pragma once

#include <unistd.h>

// Newer Android NDKs leave page size to the device at runtime.
#ifndef PAGE_SIZE
#define PAGE_SIZE (getpagesize())
#endif
