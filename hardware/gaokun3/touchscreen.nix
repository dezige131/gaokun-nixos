{
  pkgs,
  ...
}:

let
  touchWatchdogSrc = pkgs.writeText "gaokun3-touch-watchdog.c" ''
    #define _GNU_SOURCE
    #include <dirent.h>
    #include <errno.h>
    #include <fcntl.h>
    #include <limits.h>
    #include <signal.h>
    #include <stdbool.h>
    #include <stdint.h>
    #include <stdio.h>
    #include <stdlib.h>
    #include <string.h>
    #include <time.h>
    #include <unistd.h>

    #define POLL_SEC            2
    #define DPMS_GRACE_SEC      4
    #define ASKED_STALL_SEC     8
    #define GENERAL_STALL_SEC   10

    static volatile sig_atomic_t g_stop = 0;

    static void on_signal(int sig) {
        (void)sig;
        g_stop = 1;
    }

    static int64_t now_ns(clockid_t clk) {
        struct timespec ts;
        if (clock_gettime(clk, &ts) != 0)
            return -1;
        return (int64_t)ts.tv_sec * 1000000000LL + (int64_t)ts.tv_nsec;
    }

    static ssize_t read_small_file(const char *path, char *buf, size_t cap) {
        int fd = open(path, O_RDONLY | O_CLOEXEC);
        if (fd < 0)
            return -errno;
        size_t off = 0;
        while (off + 1 < cap) {
            ssize_t n = read(fd, buf + off, cap - 1 - off);
            if (n < 0) {
                if (errno == EINTR)
                    continue;
                int err = errno;
                close(fd);
                return -err;
            }
            if (n == 0)
                break;
            off += (size_t)n;
        }
        close(fd);
        buf[off] = '\0';
        return (ssize_t)off;
    }

    static bool find_dsi_dpms(char *out, size_t cap) {
        DIR *dir = opendir("/sys/class/drm");
        if (!dir)
            return false;
        struct dirent *de;
        bool found = false;
        while ((de = readdir(dir)) != NULL) {
            if (strncmp(de->d_name, "card", 4) != 0)
                continue;
            if (strstr(de->d_name, "-DSI-") == NULL)
                continue;
            int n = snprintf(out, cap, "/sys/class/drm/%s/dpms", de->d_name);
            if (n > 0 && (size_t)n < cap && access(out, R_OK) == 0) {
                found = true;
                break;
            }
        }
        closedir(dir);
        return found;
    }

    static bool find_himax_spi(char *stats_out, size_t stats_cap,
                               char *reset_out, size_t reset_cap) {
        DIR *dir = opendir("/sys/bus/spi/drivers/himax-spi");
        if (!dir)
            return false;
        struct dirent *de;
        bool found = false;
        while ((de = readdir(dir)) != NULL) {
            if (strncmp(de->d_name, "spi", 3) != 0)
                continue;
            int n1 = snprintf(stats_out, stats_cap,
                              "/sys/bus/spi/drivers/himax-spi/%s/algo/stats",
                              de->d_name);
            int n2 = snprintf(reset_out, reset_cap,
                              "/sys/bus/spi/drivers/himax-spi/%s/inplace_reset",
                              de->d_name);
            if (n1 > 0 && (size_t)n1 < stats_cap &&
                n2 > 0 && (size_t)n2 < reset_cap &&
                access(stats_out, R_OK) == 0 &&
                access(reset_out, W_OK) == 0) {
                found = true;
                break;
            }
        }
        closedir(dir);
        return found;
    }

    struct himax_stats {
        uint32_t frames;
        uint32_t frames_bad;
        uint32_t frames_read_err;
        uint32_t idle_cmds;
        uint32_t idle_frames;
        uint32_t ic_idle;
        char idle_state[32];
        bool valid;
    };

    static int read_himax_stats(const char *path, struct himax_stats *st) {
        char buf[4096];
        memset(st, 0, sizeof(*st));
        snprintf(st->idle_state, sizeof(st->idle_state), "unknown");

        ssize_t n = read_small_file(path, buf, sizeof(buf));
        if (n < 0)
            return (int)n;

        bool saw_frames = false;
        char *saveptr = NULL;
        for (char *line = strtok_r(buf, "\n", &saveptr);
             line != NULL;
             line = strtok_r(NULL, "\n", &saveptr)) {
            char key[32], val[32];
            if (sscanf(line, "%31s %31s", key, val) != 2)
                continue;
            if (strcmp(key, "frames") == 0) {
                st->frames = (uint32_t)strtoul(val, NULL, 10);
                saw_frames = true;
            } else if (strcmp(key, "frames_bad") == 0) {
                st->frames_bad = (uint32_t)strtoul(val, NULL, 10);
            } else if (strcmp(key, "frames_read_err") == 0) {
                st->frames_read_err = (uint32_t)strtoul(val, NULL, 10);
            } else if (strcmp(key, "idle_cmds") == 0) {
                st->idle_cmds = (uint32_t)strtoul(val, NULL, 10);
            } else if (strcmp(key, "idle_frames") == 0) {
                st->idle_frames = (uint32_t)strtoul(val, NULL, 10);
            } else if (strcmp(key, "ic_idle") == 0) {
                st->ic_idle = (uint32_t)strtoul(val, NULL, 10);
            } else if (strcmp(key, "idle_state") == 0) {
                snprintf(st->idle_state, sizeof(st->idle_state), "%s", val);
            }
        }
        st->valid = saw_frames;
        return saw_frames ? 0 : -EIO;
    }

    static int check_dpms_on(const char *dpms_path) {
        char buf[64];
        ssize_t n = read_small_file(dpms_path, buf, sizeof(buf));
        if (n < 0)
            return (int)n;
        while (n > 0 && (buf[n - 1] == '\n' || buf[n - 1] == '\r' || buf[n - 1] == ' '))
            buf[--n] = '\0';
        return strcmp(buf, "On") == 0 ? 1 : 0;
    }

    static int trigger_inplace_reset(const char *reset_path) {
        int fd = open(reset_path, O_WRONLY | O_CLOEXEC);
        if (fd < 0)
            return -errno;
        ssize_t w = write(fd, "1\n", 2);
        int err = (w < 0) ? errno : 0;
        close(fd);
        return (w == 2) ? 0 : (err ? -err : -EIO);
    }

    int main(void) {
        struct sigaction sa;
        memset(&sa, 0, sizeof(sa));
        sa.sa_handler = on_signal;
        sigaction(SIGTERM, &sa, NULL);
        sigaction(SIGINT, &sa, NULL);

        setvbuf(stderr, NULL, _IOLBF, 0);

        char dpms_path[PATH_MAX] = "";
        char stats_path[PATH_MAX] = "";
        char reset_path[PATH_MAX] = "";

        bool have_prev = false;
        uint64_t prev_activity = 0;
        int dpms_on_sec = 0;
        int stalled_sec = 0;
        int cooldown_sec = 0;
        int consecutive_resets = 0;

        int64_t prev_mono = now_ns(CLOCK_MONOTONIC);
        int64_t prev_boot = now_ns(CLOCK_BOOTTIME);

        fprintf(stderr, "gaokun3-touch-watchdog: started (poll=%ds grace=%ds asked=%ds general=%ds)\n",
                POLL_SEC, DPMS_GRACE_SEC, ASKED_STALL_SEC, GENERAL_STALL_SEC);

        while (!g_stop) {
            struct timespec req = { .tv_sec = POLL_SEC, .tv_nsec = 0 };
            nanosleep(&req, NULL);
            if (g_stop)
                break;

            int64_t cur_mono = now_ns(CLOCK_MONOTONIC);
            int64_t cur_boot = now_ns(CLOCK_BOOTTIME);
            if (prev_mono >= 0 && cur_mono >= 0 && prev_boot >= 0 && cur_boot >= 0) {
                int64_t mono_dt = cur_mono - prev_mono;
                int64_t prev_sleep_off = prev_boot - prev_mono;
                int64_t cur_sleep_off = cur_boot - cur_mono;
                if ((cur_sleep_off - prev_sleep_off) > 1000000000LL ||
                    mono_dt > (int64_t)POLL_SEC * 3 * 1000000000LL) {
                    /* Resumed from suspend or unexpected scheduling stall: reset grace window */
                    have_prev = false;
                    dpms_on_sec = 0;
                    stalled_sec = 0;
                    cooldown_sec = 0;
                }
            }
            prev_mono = cur_mono;
            prev_boot = cur_boot;

            if (cooldown_sec > 0) {
                cooldown_sec -= POLL_SEC;
                if (cooldown_sec < 0)
                    cooldown_sec = 0;
            }

            if (dpms_path[0] == '\0' && !find_dsi_dpms(dpms_path, sizeof(dpms_path)))
                continue;
            if (stats_path[0] == '\0' &&
                !find_himax_spi(stats_path, sizeof(stats_path), reset_path, sizeof(reset_path)))
                continue;

            int dpms_on = check_dpms_on(dpms_path);
            if (dpms_on < 0) {
                dpms_path[0] = '\0';
                have_prev = false;
                dpms_on_sec = 0;
                stalled_sec = 0;
                continue;
            }
            if (dpms_on == 0) {
                have_prev = false;
                dpms_on_sec = 0;
                stalled_sec = 0;
                consecutive_resets = 0;
                continue;
            }

            dpms_on_sec += POLL_SEC;
            if (dpms_on_sec < DPMS_GRACE_SEC)
                continue;

            struct himax_stats st;
            int r = read_himax_stats(stats_path, &st);
            if (r < 0) {
                stats_path[0] = '\0';
                reset_path[0] = '\0';
                have_prev = false;
                stalled_sec = 0;
                continue;
            }

            uint64_t activity = (uint64_t)st.frames +
                                (uint64_t)st.frames_bad +
                                (uint64_t)st.frames_read_err;

            if (!have_prev) {
                prev_activity = activity;
                have_prev = true;
                stalled_sec = 0;
                continue;
            }

            if (activity != prev_activity) {
                prev_activity = activity;
                stalled_sec = 0;
                consecutive_resets = 0;
                continue;
            }

            stalled_sec += POLL_SEC;
            int threshold = (strcmp(st.idle_state, "asked") == 0)
                            ? ASKED_STALL_SEC
                            : GENERAL_STALL_SEC;

            if (stalled_sec < threshold || cooldown_sec > 0)
                continue;

            /* Re-verify DPMS is still On right before triggering in-place reset */
            if (check_dpms_on(dpms_path) != 1) {
                have_prev = false;
                dpms_on_sec = 0;
                stalled_sec = 0;
                continue;
            }

            int rc = trigger_inplace_reset(reset_path);
            if (rc == 0) {
                consecutive_resets++;
                int backoff = (consecutive_resets == 1) ? 10 :
                              (consecutive_resets == 2) ? 30 : 60;
                fprintf(stderr,
                        "gaokun3-touch-watchdog: touch IC stalled %ds with dpms=On "
                        "(frames=%u bad=%u read_err=%u idle_state=%s ic_idle=%u idle_cmds=%u); "
                        "inplace_reset succeeded (attempt #%d, cooldown=%ds)\n",
                        stalled_sec, st.frames, st.frames_bad, st.frames_read_err,
                        st.idle_state, st.ic_idle, st.idle_cmds,
                        consecutive_resets, backoff);
                cooldown_sec = backoff;
                have_prev = false;
                dpms_on_sec = 0;
                stalled_sec = 0;
            } else if (rc == -EHOSTDOWN) {
                /* Panel turned off right as we attempted reset; harmless race */
                have_prev = false;
                dpms_on_sec = 0;
                stalled_sec = 0;
            } else {
                consecutive_resets++;
                int backoff = (consecutive_resets == 1) ? 10 :
                              (consecutive_resets == 2) ? 30 : 60;
                fprintf(stderr,
                        "gaokun3-touch-watchdog: inplace_reset failed (%s) after %ds stall "
                        "(idle_state=%s ic_idle=%u frames=%u, cooldown=%ds)\n",
                        strerror(-rc), stalled_sec, st.idle_state, st.ic_idle,
                        st.frames, backoff);
                cooldown_sec = backoff;
                stalled_sec = 0;
                if (rc == -ENOENT || rc == -ENODEV) {
                    stats_path[0] = '\0';
                    reset_path[0] = '\0';
                    have_prev = false;
                }
            }
        }

        fprintf(stderr, "gaokun3-touch-watchdog: stopping\n");
        return 0;
    }
  '';

  touchWatchdog = pkgs.runCommandCC "gaokun3-touch-watchdog" { } ''
    mkdir -p "$out/bin"
    "$CC" -O2 -Wall -Wextra -Werror "${touchWatchdogSrc}" -o "$out/bin/gaokun3-touch-watchdog"
  '';
in
{
  # Bind touchscreens & external pen displays to their physically paired DRM outputs
  # so Wayland compositors (Denial, KDE KWin, etc.) route touch coordinates and
  # display rotation transforms to the correct monitor:
  #   - Built-in Himax HX83121A SPI touchscreen (998000.spi) -> DSI-1
  #   - Type-C Port 0 (usb_0 @ a6f8800.usb) <-> mdss0_dp0    -> DP-1
  #   - Type-C Port 1 (usb_1 @ a8f8800.usb) <-> mdss0_dp1    -> DP-2
  services.udev.extraRules = ''
    ACTION=="add|change", SUBSYSTEM=="input", KERNEL=="event*", ENV{ID_INPUT_TOUCHSCREEN}=="1", DEVPATH=="*/998000.spi/*", ENV{WL_OUTPUT}="DSI-1"
    ACTION=="add|change", SUBSYSTEM=="input", KERNEL=="event*", ENV{ID_INPUT_TOUCHSCREEN}=="1", DEVPATH=="*/a6f8800.usb/*", ENV{WL_OUTPUT}="DP-1"
    ACTION=="add|change", SUBSYSTEM=="input", KERNEL=="event*", ENV{ID_INPUT_TOUCHSCREEN}=="1", DEVPATH=="*/a8f8800.usb/*", ENV{WL_OUTPUT}="DP-2"
    ACTION=="add|change", SUBSYSTEM=="input", KERNEL=="event*", ENV{ID_INPUT_TABLET}=="1", DEVPATH=="*/a6f8800.usb/*", ENV{WL_OUTPUT}="DP-1"
    ACTION=="add|change", SUBSYSTEM=="input", KERNEL=="event*", ENV{ID_INPUT_TABLET}=="1", DEVPATH=="*/a8f8800.usb/*", ENV{WL_OUTPUT}="DP-2"
  '';

  # Lightweight watchdog for the Himax HX83121A TDDI touchscreen (himax-spi).
  # Keeps firmware IDLE power saving enabled (idle_ms = 3000) while automatically
  # recovering via sysfs inplace_reset (~150 ms, zero display blanking) if the
  # touch IC stops generating frames while the DSI panel is powered on (e.g.
  # intermittent lockups on HIMAX_CMD_ENTER_IDLE transitions where idle_state
  # stays "asked" and IRQ 259 stops firing).
  systemd.services.gaokun3-touch-watchdog = {
    description = "Himax HX83121A touchscreen stall recovery watchdog";
    wantedBy = [ "multi-user.target" ];
    after = [ "systemd-modules-load.service" ];
    serviceConfig = {
      Type = "simple";
      ExecStart = "${touchWatchdog}/bin/gaokun3-touch-watchdog";
      Restart = "always";
      RestartSec = 5;
      OOMScoreAdjust = -500;
      PrivateTmp = true;
      NoNewPrivileges = true;
    };
  };
}
