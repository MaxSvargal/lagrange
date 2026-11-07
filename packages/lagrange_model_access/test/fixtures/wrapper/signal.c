/* Harness for the wrapper's signal safety. kill() and fork() are replaced, so
 * no signal is ever sent: kill_child_nicely() must never reach kill() with a
 * pid <= 0 (kill(-1) is every process of the user, kill(0) the whole group),
 * and fork_exec() must stop when fork() fails. */
#include <stdio.h>
#include <string.h>
#include <sys/types.h>
#include <unistd.h>

static int bad_kill_target;
static int kill_calls;
static char targets[256];

static int fake_kill(pid_t pid, int sig)
{
    (void) sig;
    kill_calls++;
    if (pid <= 0)
        bad_kill_target = 1;
    size_t used = strlen(targets);
    snprintf(targets + used, sizeof(targets) - used, " %d", (int) pid);
    return -1;
}

static pid_t fake_fork(void)
{
    return -1;
}

#define kill fake_kill
#define fork fake_fork
#define main muontrap_main
#include "muontrap.c"
#undef main
#undef kill
#undef fork

int main(int argc, char **argv)
{
    if (argc == 2 && strcmp(argv[1], "kill") == 0) {
        kill_child_nicely(-1);
        kill_child_nicely(0);
        fprintf(stderr, "kill calls %d bad target %d", kill_calls, bad_kill_target);
        return kill_calls == 0 && !bad_kill_target ? 0 : 1;
    }

    /* The group signal: only a group this wrapper made its child lead is
     * signalled as a group, so a pgid of 0 or 1 never becomes kill(0) or
     * kill(-1). fake_kill fails every call, so each kill_child_nicely stops
     * after its first signal. */
    if (argc == 2 && strcmp(argv[1], "group") == 0) {
        child_pgid = 0;
        kill_child_nicely(42);
        child_pgid = 1;
        kill_child_nicely(42);
        child_pgid = 42;
        kill_child_nicely(42);
        child_pgid = 1;
        sweep_child_group();
        child_pgid = 42;
        sweep_child_group();
        fprintf(stderr, "targets%s", targets);
        return 0;
    }

    if (argc == 2 && strcmp(argv[1], "fork") == 0) {
        char *const child_argv[] = {"true", NULL};
        fork_exec("true", child_argv);
        fprintf(stderr, "fork_exec returned after fork failed");
        return 1;
    }

    return 2;
}
