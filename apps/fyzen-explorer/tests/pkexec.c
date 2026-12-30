// Stands in for polkit in admin.sh. Installed setuid root in a private user
// namespace, it becomes that namespace's root without asking, or refuses.
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/prctl.h>
#include <unistd.h>

int main(int argc, char **argv) {
  const char *refuse = getenv("FYZEN_TEST_REFUSE");
  if (refuse && access(refuse, F_OK) == 0)
    return 126;
  int first = 1;
  while (first < argc && strncmp(argv[first], "--", 2) == 0)
    first++;
  if (first == argc)
    return 127;
  char uid[32];
  snprintf(uid, sizeof uid, "%u", getuid());
  if (setgid(0) || setuid(0))
    return 127;
  // What the real one does: a clean environment, and an end with its parent.
  clearenv();
  setenv("PATH", "/usr/sbin:/usr/bin:/sbin:/bin", 1);
  setenv("HOME", "/root", 1);
  setenv("PKEXEC_UID", uid, 1);
  prctl(PR_SET_PDEATHSIG, SIGTERM);
  if (chdir("/"))
    return 127;
  execv(argv[first], argv + first);
  return 127;
}
