#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

static const char *INSTALL_DIR = "/Library/Application Support/hiclash";
static const char *MIHOMO_PATH = "/Library/Application Support/hiclash/mihomo";

static int sig_pipe[2] = {-1, -1};

static void signal_handler(int sig) {
    int saved = errno;
    unsigned char byte = (unsigned char)(sig & 0xff);
    if (sig_pipe[1] >= 0) {
        ssize_t unused = write(sig_pipe[1], &byte, 1);
        (void)unused;
    }
    errno = saved;
}

static bool verify_root_owned_dir(const char *path) {
    struct stat st;
    if (lstat(path, &st) != 0) return false;
    if (!S_ISDIR(st.st_mode)) return false;
    if (st.st_uid != 0) return false;
    if ((st.st_mode & (S_IWGRP | S_IWOTH)) != 0) return false;
    return true;
}

static bool verify_root_owned_exec(const char *path) {
    struct stat st;
    if (lstat(path, &st) != 0) return false;
    if (!S_ISREG(st.st_mode)) return false;
    if (st.st_uid != 0) return false;
    if ((st.st_mode & S_IXUSR) == 0) return false;
    if ((st.st_mode & (S_IWGRP | S_IWOTH)) != 0) return false;
    return true;
}

/* Restore ownership of root-created regular files directly inside config_dir (e.g. cache.db)
 * so subsequent non-root Mihomo sessions can read/write them cleanly. Never follows symlinks. */
static void restore_config_dir_ownership(const char *config_dir, uid_t uid, gid_t gid) {
    if (!config_dir || uid == 0) return;
    DIR *dir = opendir(config_dir);
    if (!dir) return;

    struct dirent *ent;
    char fullpath[PATH_MAX];
    while ((ent = readdir(dir)) != NULL) {
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
        int n = snprintf(fullpath, sizeof(fullpath), "%s/%s", config_dir, ent->d_name);
        if (n <= 0 || (size_t)n >= sizeof(fullpath)) continue;

        struct stat st;
        if (lstat(fullpath, &st) == 0 && S_ISREG(st.st_mode) && st.st_uid == 0) {
            (void)chown(fullpath, uid, gid);
        }
    }
    closedir(dir);
}

static void terminate_child_gracefully(pid_t child_pid) {
    if (child_pid <= 0) return;
    kill(child_pid, SIGTERM);
    for (int i = 0; i < 50; i++) {
        int st = 0;
        pid_t r = waitpid(child_pid, &st, WNOHANG);
        if (r == child_pid || r < 0) return;
        usleep(50000); // 50ms * 50 = 2.5s max for clean utun & route teardown
    }
    kill(child_pid, SIGKILL);
    int st = 0;
    (void)waitpid(child_pid, &st, 0);
}

int main(int argc, char *argv[]) {
    uid_t orig_uid = getuid();
    gid_t orig_gid = getgid();

    if (!verify_root_owned_dir(INSTALL_DIR) || !verify_root_owned_exec(MIHOMO_PATH)) {
        fprintf(stderr, "hiclash-helper: privileged Mihomo binary is missing or has invalid permissions\n");
        return 126;
    }

    /* Strictly whitelist Mihomo flags: -d <dir> -f <file> -ext-ctl 127.0.0.1:<port> -secret <token> */
    const char *child_argv[16];
    int child_argc = 0;
    child_argv[child_argc++] = MIHOMO_PATH;
    const char *config_dir = NULL;

    for (int i = 1; i < argc; i++) {
        if (child_argc + 2 >= 15) {
            fprintf(stderr, "hiclash-helper: too many arguments\n");
            return 2;
        }
        const char *flag = argv[i];
        if (strcmp(flag, "-d") == 0 ||
            strcmp(flag, "-f") == 0 ||
            strcmp(flag, "-ext-ctl") == 0 ||
            strcmp(flag, "-secret") == 0) {
            if (i + 1 >= argc) {
                fprintf(stderr, "hiclash-helper: missing value for %s\n", flag);
                return 2;
            }
            const char *val = argv[++i];
            if (strcmp(flag, "-ext-ctl") == 0 && strncmp(val, "127.0.0.1:", 10) != 0) {
                fprintf(stderr, "hiclash-helper: -ext-ctl must bind to 127.0.0.1\n");
                return 2;
            }
            if (strcmp(flag, "-d") == 0) {
                config_dir = val;
            }
            child_argv[child_argc++] = flag;
            child_argv[child_argc++] = val;
        } else {
            fprintf(stderr, "hiclash-helper: disallowed argument: %s\n", flag);
            return 2;
        }
    }
    child_argv[child_argc] = NULL;

    if (setgid(0) != 0 || setuid(0) != 0) {
        perror("hiclash-helper: setuid(0) failed");
        return 126;
    }

    if (pipe(sig_pipe) != 0) {
        perror("hiclash-helper: pipe failed");
        return 1;
    }
    fcntl(sig_pipe[0], F_SETFL, O_NONBLOCK);
    fcntl(sig_pipe[1], F_SETFL, O_NONBLOCK);
    fcntl(sig_pipe[0], F_SETFD, FD_CLOEXEC);
    fcntl(sig_pipe[1], F_SETFD, FD_CLOEXEC);

    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = signal_handler;
    sa.sa_flags = SA_RESTART;
    sigaction(SIGCHLD, &sa, NULL);
    sigaction(SIGTERM, &sa, NULL);
    sigaction(SIGINT, &sa, NULL);
    signal(SIGPIPE, SIG_IGN);

    pid_t child = fork();
    if (child < 0) {
        perror("hiclash-helper: fork failed");
        return 1;
    }

    if (child == 0) {
        /* Detach child stdin from the parent's lifecycle control pipe */
        int devnull = open("/dev/null", O_RDONLY);
        if (devnull >= 0) {
            dup2(devnull, STDIN_FILENO);
            if (devnull > 2) close(devnull);
        }
        signal(SIGCHLD, SIG_DFL);
        signal(SIGTERM, SIG_DFL);
        signal(SIGINT, SIG_DFL);
        signal(SIGPIPE, SIG_DFL);
        execv(MIHOMO_PATH, (char *const *)child_argv);
        perror("hiclash-helper: execv mihomo failed");
        _exit(127);
    }

    /* Monitor parent stdin pipe (EOF/HUP -> graceful stop) and child exit via sig_pipe */
    int exit_code = 0;
    bool child_exited = false;

    while (!child_exited) {
        struct pollfd fds[2];
        fds[0].fd = STDIN_FILENO;
        fds[0].events = POLLIN;
        fds[0].revents = 0;
        fds[1].fd = sig_pipe[0];
        fds[1].events = POLLIN;
        fds[1].revents = 0;

        int ret = poll(fds, 2, -1);
        if (ret < 0) {
            if (errno == EINTR) continue;
            break;
        }

        if (fds[1].revents & POLLIN) {
            unsigned char buf[32];
            bool got_term = false;
            ssize_t n;
            while ((n = read(sig_pipe[0], buf, sizeof(buf))) > 0) {
                for (ssize_t k = 0; k < n; k++) {
                    if (buf[k] == SIGTERM || buf[k] == SIGINT) {
                        got_term = true;
                    }
                }
            }
            int st = 0;
            pid_t r = waitpid(child, &st, WNOHANG);
            if (r == child) {
                child_exited = true;
                if (WIFEXITED(st)) exit_code = WEXITSTATUS(st);
                else if (WIFSIGNALED(st)) exit_code = 128 + WTERMSIG(st);
                break;
            }
            if (got_term) {
                terminate_child_gracefully(child);
                child_exited = true;
                exit_code = 0;
                break;
            }
        }

        if (fds[0].revents & (POLLIN | POLLHUP | POLLERR | POLLNVAL)) {
            char cmd[64];
            ssize_t n = read(STDIN_FILENO, cmd, sizeof(cmd) - 1);
            if (n <= 0) {
                /* Parent closed pipe or crashed -> gracefully stop root Mihomo */
                terminate_child_gracefully(child);
                child_exited = true;
                exit_code = 0;
                break;
            }
            cmd[n] = '\0';
            if (strstr(cmd, "STOP") != NULL) {
                terminate_child_gracefully(child);
                child_exited = true;
                exit_code = 0;
                break;
            }
        }
    }

    restore_config_dir_ownership(config_dir, orig_uid, orig_gid);
    return exit_code;
}
