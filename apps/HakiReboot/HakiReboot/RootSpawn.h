#ifndef HAKI_ROOT_SPAWN_H
#define HAKI_ROOT_SPAWN_H

#include <stddef.h>

/*
 * `path argument' run as root; what it printed (stdout and stderr) into `output'. Its exit status, 128 + the signal
 * that ended it, or -errno when it could not be started.
 */
int haki_spawn_root(const char *path, const char *argument, char *output, size_t length);

#endif
