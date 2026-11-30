/*
 * hakireboot-helper <reboot|bootloader|halt>: what HakiReboot asks for, done as root (the app spawns it with TrollStore's
 * persona override: uid 0).
 *
 *   reboot       iOS again: kern.hakios.reboot_to=normal, then launchd's full restart (as `launchctl reboot`)
 *   bootloader   ABL's fastboot: kern.hakios.reboot_to=bootloader (the kernel writes the PMIC's reboot reason just
 *                before the reset; drivers/power/hakios.reboot8998.c), then the same restart
 *   halt         power off: kern.hakios.reboot_to=normal, then launchd's halt (as `launchctl reboot halt`)
 *
 * launchd stops every service first (and the data volume is saved and unmounted as for any restart); only then does
 * the kernel reset. The flags are Procursus launchctl's (its reboot_cmd): RB2_FULLREBOOT, and RB_HALT for halt.
 *
 * Exit: 0 asked (the phone goes down), 64 usage, 69 no reboot3, 70 the kernel refused the boot loader (the message
 * says why: ENOENT a kernel without REBOOT8998, ENODEV no PMIC channel of ours), 71 launchd refused, 77 not root.
 */
#include <dlfcn.h>
#include <errno.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/sysctl.h>
#include <unistd.h>

#define RB_HALT         0x08ULL
#define RB2_FULLREBOOT  0x8000000000000000ULL

typedef int (*reboot3_t)(uint64_t flags, ...);

static int
set_reboot_to(const char *value)
{
	return sysctlbyname("kern.hakios.reboot_to", NULL, NULL, (void *)value, strlen(value) + 1) == 0 ? 0 : errno;
}

int
main(int argc, char *argv[])
{
	uint64_t flags;
	bool bootloader = false;
	reboot3_t reboot3;
	int error;

	if (argc != 2) {
		fprintf(stderr, "usage: hakireboot-helper reboot|bootloader|halt\n");
		return 64;
	}
	if (strcmp(argv[1], "reboot") == 0) {
		flags = RB2_FULLREBOOT;
	} else if (strcmp(argv[1], "bootloader") == 0) {
		flags = RB2_FULLREBOOT;
		bootloader = true;
	} else if (strcmp(argv[1], "halt") == 0) {
		flags = RB2_FULLREBOOT | RB_HALT;
	} else {
		fprintf(stderr, "hakireboot-helper: %s: not reboot, bootloader or halt\n", argv[1]);
		return 64;
	}
	if (geteuid() != 0) {
		fprintf(stderr, "hakireboot-helper: not root (uid %d): TrollStore's persona override did not take\n", getuid());
		return 77;
	}
	reboot3 = (reboot3_t)dlsym(RTLD_DEFAULT, "reboot3");
	if (reboot3 == NULL) {
		fprintf(stderr, "hakireboot-helper: libSystem has no reboot3\n");
		return 69;
	}
	/* a restart or power-off of its own clears an earlier request (ENOENT: a kernel without it, nothing to clear) */
	error = set_reboot_to(bootloader ? "bootloader" : "normal");
	if (error != 0 && (bootloader || error != ENOENT)) {
		fprintf(stderr, "hakireboot-helper: kern.hakios.reboot_to=%s: %s\n", bootloader ? "bootloader" : "normal",
		    strerror(error));
		if (bootloader) {
			return 70;
		}
	}
	sync();
	error = reboot3(flags);
	if (error != 0) {
		if (bootloader) {
			(void)set_reboot_to("normal");
		}
		fprintf(stderr, "hakireboot-helper: launchd refused the %s: %d (%s)\n", argv[1], error, strerror(error));
		return 71;
	}
	return 0;
}
