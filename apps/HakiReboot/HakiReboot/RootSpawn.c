/*
 * The helper run as root, the way TrollStore runs its own (spawnRoot): posix_spawn with the persona override, uid and
 * gid 0. This needs com.apple.private.persona-mgmt (HakiReboot.entitlements); HakiOS's kernel lets it through.
 */
#include "RootSpawn.h"

#include <errno.h>
#include <spawn.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#define POSIX_SPAWN_PERSONA_FLAGS_OVERRIDE 1
extern int posix_spawnattr_set_persona_np(const posix_spawnattr_t *__restrict, uid_t, uint32_t);
extern int posix_spawnattr_set_persona_uid_np(const posix_spawnattr_t *__restrict, uid_t);
extern int posix_spawnattr_set_persona_gid_np(const posix_spawnattr_t *__restrict, uid_t);

extern char **environ;

int
haki_spawn_root(const char *path, const char *argument, char *output, size_t length)
{
	posix_spawnattr_t attr;
	posix_spawn_file_actions_t actions;
	char *argv[] = { (char *)path, (char *)argument, NULL };
	int pipefd[2], status = 0, error;
	size_t used = 0;
	pid_t pid;

	if (length > 0) {
		output[0] = 0;
	}
	if (pipe(pipefd) != 0) {
		return -errno;
	}
	posix_spawnattr_init(&attr);
	posix_spawnattr_set_persona_np(&attr, 99, POSIX_SPAWN_PERSONA_FLAGS_OVERRIDE);
	posix_spawnattr_set_persona_uid_np(&attr, 0);
	posix_spawnattr_set_persona_gid_np(&attr, 0);
	posix_spawn_file_actions_init(&actions);
	posix_spawn_file_actions_adddup2(&actions, pipefd[1], STDOUT_FILENO);
	posix_spawn_file_actions_adddup2(&actions, pipefd[1], STDERR_FILENO);
	posix_spawn_file_actions_addclose(&actions, pipefd[0]);
	error = posix_spawn(&pid, path, &actions, &attr, argv, environ);
	posix_spawn_file_actions_destroy(&actions);
	posix_spawnattr_destroy(&attr);
	close(pipefd[1]);
	if (error != 0) {
		close(pipefd[0]);
		return -error;
	}
	/* everything the helper says is read (so that it never blocks on a full pipe); what fits is kept */
	for (;;) {
		char chunk[256];
		ssize_t n = read(pipefd[0], chunk, sizeof(chunk));

		if (n < 0 && errno == EINTR) {
			continue;
		}
		if (n <= 0) {
			break;
		}
		for (ssize_t i = 0; i < n && used + 1 < length; i++) {
			output[used++] = chunk[i];
		}
	}
	if (length > 0) {
		output[used] = 0;
	}
	close(pipefd[0]);
	if (waitpid(pid, &status, 0) < 0) {
		return -errno;
	}
	return WIFEXITED(status) ? WEXITSTATUS(status) : 128 + (WIFSIGNALED(status) ? WTERMSIG(status) : 0);
}
