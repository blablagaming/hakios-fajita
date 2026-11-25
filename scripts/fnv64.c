/*
 * fnv64 FILE: FILE's FNV-1a, 64 bits, in hex -- the hash xnuloader's "oem ramdisk fnv" gives of what a download put in
 * the resident area, and the one darwin's system image header keeps (xnuloader/loader.c: ufs_fnv()). Built and kept by
 * image-fnv.sh.
 */
#include <stdint.h>
#include <stdio.h>

int
main(int argc, char **argv)
{
	static unsigned char buffer[1 << 20];
	uint64_t h = 0xcbf29ce484222325ULL;
	FILE *f = argc == 2 ? fopen(argv[1], "rb") : NULL;
	size_t n;

	if (f == NULL) {
		fprintf(stderr, "usage: fnv64 FILE\n");
		return 1;
	}
	while ((n = fread(buffer, 1, sizeof(buffer), f)) > 0) {
		for (size_t i = 0; i < n; i++) {
			h = (h ^ buffer[i]) * 0x100000001b3ULL;
		}
	}
	fclose(f);
	printf("%016llx\n", (unsigned long long)h);
	return 0;
}
