/* Harness for the wrapper's signal safety. kill() and fork() are replaced, so
 * no signal is ever sent: kill_child_nicely() must never reach kill() with a
 * pid <= 0 (kill(-1) is every process of the user, kill(0) the whole group),
 * and fork_exec() must stop when fork() fails. */
#include <stdio.h>
#include <sys/types.h>
#include <unistd.h>

static int bad_kill_target;
static int kill_calls;

static int fake_kill(pid_t pid, int sig)
{
    (void) sig;
    kill_calls++;
    if (pid <= 0)
        bad_kill_target = 1;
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

    if (argc == 2 && strcmp(argv[1], "fork") == 0) {
        char *const child_argv[] = {"true", NULL};
        fork_exec("true", child_argv);
        fprintf(stderr, "fork_exec returned after fork failed");
        return 1;
    }

    return 2;
}
