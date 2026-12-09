// sfsim-inputd: input glue between QEMU and Sailfish OS.
//
//  * Touch: QEMU's absolute pointer (usb-tablet) becomes a direct-touch multitouch
//    screen, so Sailfish sees fingers, not a mouse. Button down = finger down.
//    Hold Alt while dragging for a two-finger pinch mirrored around the centre.
//  * Rotation: a virtual accelerometer that sensorfw reads. Cmd+Left / Cmd+Right in
//    the simulator window (Meta in the guest) turn the "phone"; so does writing
//    portrait | landscape | portrait-inverted | landscape-inverted | left | right
//    to /run/sailfish-sim/orientation (sfsim rotate does that).
//
// SPDX-License-Identifier: Apache-2.0
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <linux/uinput.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <unistd.h>

#define MAXV 32767
#define G 1000 /* 1 g in the accelerometer's units (milli-g) */
#define FIFO "/run/sailfish-sim/orientation"
#define STATE "/run/sailfish-sim/orientation.state"
#define BITS(n) (((n) + 8 * sizeof(long) - 1) / (8 * sizeof(long)))
static int test_bit(int b, const unsigned long *a) { return (a[b / (8 * sizeof(long))] >> (b % (8 * sizeof(long)))) & 1; }

static int is_tablet(int fd) {
    unsigned long ev[BITS(EV_MAX + 1)] = {0}, abs[BITS(ABS_MAX + 1)] = {0}, key[BITS(KEY_MAX + 1)] = {0};
    if (ioctl(fd, EVIOCGBIT(0, sizeof ev), ev) < 0) return 0;
    ioctl(fd, EVIOCGBIT(EV_ABS, sizeof abs), abs);
    ioctl(fd, EVIOCGBIT(EV_KEY, sizeof key), key);
    return test_bit(EV_ABS, ev) && test_bit(ABS_X, abs) && test_bit(ABS_Y, abs) &&
           test_bit(BTN_LEFT, key) && !test_bit(BTN_TOUCH, key) && !test_bit(ABS_MT_SLOT, abs);
}

static int is_keyboard(int fd) {
    unsigned long key[BITS(KEY_MAX + 1)] = {0};
    if (ioctl(fd, EVIOCGBIT(EV_KEY, sizeof key), key) < 0) return 0;
    return test_bit(KEY_LEFTALT, key) && test_bit(KEY_A, key);
}

static int open_matching(int (*match)(int), char *name, size_t n) {
    DIR *d = opendir("/dev/input");
    struct dirent *e;
    if (!d) return -1;
    while ((e = readdir(d))) {
        if (strncmp(e->d_name, "event", 5)) continue;
        char p[280];
        snprintf(p, sizeof p, "/dev/input/%s", e->d_name);
        int fd = open(p, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
        if (fd < 0) continue;
        char nm[256] = "";
        ioctl(fd, EVIOCGNAME(sizeof nm), nm);
        if (strstr(nm, "sailfish-sim") == NULL && match(fd)) {
            if (name) snprintf(name, n, "%.200s (%s)", nm, p);
            closedir(d);
            return fd;
        }
        close(fd);
    }
    closedir(d);
    return -1;
}

static void emit(int fd, int type, int code, int val) {
    struct input_event ie = {.type = type, .code = code, .value = val};
    if (write(fd, &ie, sizeof ie) < 0) perror("uinput write");
}
// Legacy uinput_user_dev setup: works with old kernel headers (Sailfish's are pre-4.5)
static struct uinput_user_dev udev_setup;
static void absrange(int fd, int code, int min, int max) {
    (void)fd;
    udev_setup.absmin[code] = min;
    udev_setup.absmax[code] = max;
}
static int uinput_create(int fd, const char *name, int product) {
    snprintf(udev_setup.name, sizeof udev_setup.name, "%s", name);
    udev_setup.id.bustype = BUS_VIRTUAL; udev_setup.id.vendor = 0x5a17;
    udev_setup.id.product = product; udev_setup.id.version = 1;
    int r = write(fd, &udev_setup, sizeof udev_setup) != sizeof udev_setup || ioctl(fd, UI_DEV_CREATE) < 0 ? -1 : 0;
    memset(&udev_setup, 0, sizeof udev_setup);
    return r;
}

static int make_touch(void) {
    int fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) return -1;
    ioctl(fd, UI_SET_EVBIT, EV_KEY);
    ioctl(fd, UI_SET_KEYBIT, BTN_TOUCH);
    ioctl(fd, UI_SET_KEYBIT, BTN_TOOL_FINGER);
    ioctl(fd, UI_SET_KEYBIT, BTN_TOOL_DOUBLETAP);
    ioctl(fd, UI_SET_EVBIT, EV_ABS);
    int codes[] = {ABS_X, ABS_Y, ABS_MT_SLOT, ABS_MT_TRACKING_ID, ABS_MT_POSITION_X, ABS_MT_POSITION_Y, ABS_MT_TOUCH_MAJOR, ABS_MT_PRESSURE};
    for (unsigned i = 0; i < sizeof codes / sizeof *codes; i++) ioctl(fd, UI_SET_ABSBIT, codes[i]);
    ioctl(fd, UI_SET_PROPBIT, INPUT_PROP_DIRECT);
    absrange(fd, ABS_X, 0, MAXV); absrange(fd, ABS_Y, 0, MAXV);
    absrange(fd, ABS_MT_POSITION_X, 0, MAXV); absrange(fd, ABS_MT_POSITION_Y, 0, MAXV);
    absrange(fd, ABS_MT_SLOT, 0, 1); absrange(fd, ABS_MT_TRACKING_ID, 0, 65535);
    absrange(fd, ABS_MT_TOUCH_MAJOR, 0, 255); absrange(fd, ABS_MT_PRESSURE, 0, 255);
    return uinput_create(fd, "sailfish-sim touchscreen", 1) < 0 ? -1 : fd;
}

static int make_accel(void) {
    int fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) return -1;
    ioctl(fd, UI_SET_EVBIT, EV_ABS);
    ioctl(fd, UI_SET_ABSBIT, ABS_X); ioctl(fd, UI_SET_ABSBIT, ABS_Y); ioctl(fd, UI_SET_ABSBIT, ABS_Z);
    ioctl(fd, UI_SET_PROPBIT, INPUT_PROP_ACCELEROMETER);
    absrange(fd, ABS_X, -2 * G, 2 * G); absrange(fd, ABS_Y, -2 * G, 2 * G); absrange(fd, ABS_Z, -2 * G, 2 * G);
    return uinput_create(fd, "sailfish-sim accelerometer", 2) < 0 ? -1 : fd;
}

// 0 portrait, 1 landscape (top edge to the left), 2 portrait upside down, 3 landscape (top to the right)
static const char *names[] = {"portrait", "landscape", "portrait-inverted", "landscape-inverted"};
static int orient = 0;
static void set_orient(int o) {
    orient = ((o % 4) + 4) % 4;
    FILE *f = fopen(STATE, "w");
    if (f) { fprintf(f, "%s\n", names[orient]); fclose(f); }
}
static void accel_sample(int fd) {
    static int jitter;
    // what a phone held upright in that orientation measures (reaction to gravity)
    static const int gx[] = {0, G, 0, -G}, gy[] = {G, 0, -G, 0};
    jitter = !jitter; // evdev drops repeated values; keep the stream alive
    emit(fd, EV_ABS, ABS_X, gx[orient] + jitter);
    emit(fd, EV_ABS, ABS_Y, gy[orient] - jitter);
    emit(fd, EV_ABS, ABS_Z, 60 + jitter);
    emit(fd, EV_SYN, SYN_REPORT, 0);
}
static void fifo_command(int ffd) {
    char buf[128];
    ssize_t n = read(ffd, buf, sizeof buf - 1);
    if (n <= 0) return;
    buf[n] = 0;
    for (char *w = strtok(buf, " \n"); w; w = strtok(NULL, " \n")) {
        if (!strcmp(w, "left")) set_orient(orient + 1);
        else if (!strcmp(w, "right")) set_orient(orient - 1);
        else for (int i = 0; i < 4; i++) if (!strcmp(w, names[i])) set_orient(i);
    }
}

static int scale(int v, int min, int max) { return max > min ? (int)((long)(v - min) * MAXV / (max - min)) : v; }

int main(void) {
    char tname[300] = "";
    int tfd = -1;
    for (int i = 0; i < 300 && (tfd = open_matching(is_tablet, tname, sizeof tname)) < 0; i++) usleep(100000);
    if (tfd < 0) { fprintf(stderr, "sfsim-inputd: no absolute pointer found\n"); return 1; }
    struct input_absinfo ax, ay;
    ioctl(tfd, EVIOCGABS(ABS_X), &ax);
    ioctl(tfd, EVIOCGABS(ABS_Y), &ay);
    if (ioctl(tfd, EVIOCGRAB, 1) < 0) perror("EVIOCGRAB");
    int touch = make_touch(), accel = make_accel();
    if (touch < 0 || accel < 0) { perror("sfsim-inputd: uinput"); return 1; }
    int kfd = open_matching(is_keyboard, NULL, 0); // read-only peek for Alt and Cmd shortcuts
    mkdir("/run/sailfish-sim", 0755);
    mkfifo(FIFO, 0666); chmod(FIFO, 0666);
    int ffd = open(FIFO, O_RDWR | O_NONBLOCK | O_CLOEXEC);
    set_orient(0);
    fprintf(stderr, "sfsim-inputd: %s -> touchscreen; accelerometer ready\n", tname);

    int x = MAXV / 2, y = MAXV / 2, down = 0, pinch = 0, alt = 0, meta = 0, tid = 0;
    for (;;) {
        struct pollfd p[3] = {{.fd = tfd, .events = POLLIN}, {.fd = kfd, .events = POLLIN}, {.fd = ffd, .events = POLLIN}};
        int r = poll(p, 3, 100);
        if (r < 0) { if (errno == EINTR) continue; return 1; }
        if (r == 0) { accel_sample(accel); continue; }
        struct input_event ev;
        if (kfd >= 0 && (p[1].revents & POLLIN))
            while (read(kfd, &ev, sizeof ev) == sizeof ev) {
                if (ev.type != EV_KEY) continue;
                if (ev.code == KEY_LEFTALT || ev.code == KEY_RIGHTALT) alt = ev.value != 0;
                else if (ev.code == KEY_LEFTMETA || ev.code == KEY_RIGHTMETA) meta = ev.value != 0;
                else if (meta && ev.value == 1 && ev.code == KEY_LEFT) set_orient(orient + 1);
                else if (meta && ev.value == 1 && ev.code == KEY_RIGHT) set_orient(orient - 1);
            }
        if (ffd >= 0 && (p[2].revents & POLLIN)) fifo_command(ffd);
        if (p[0].revents & (POLLERR | POLLHUP)) return 1; // systemd restarts us
        if (!(p[0].revents & POLLIN)) continue;
        int changed = 0, pressed = -1;
        while (read(tfd, &ev, sizeof ev) == sizeof ev) {
            if (ev.type == EV_ABS && ev.code == ABS_X) { x = scale(ev.value, ax.minimum, ax.maximum); changed = 1; }
            else if (ev.type == EV_ABS && ev.code == ABS_Y) { y = scale(ev.value, ay.minimum, ay.maximum); changed = 1; }
            else if (ev.type == EV_KEY && ev.code == BTN_LEFT) pressed = ev.value != 0;
            else if (ev.type == EV_SYN && ev.code == SYN_REPORT) {
                if (pressed == 1 && !down) { down = 1; pinch = alt; tid = (tid + 2) & 0xfffe; }
                if (down && (changed || pressed >= 0)) {
                    int fingers = pinch ? 2 : 1;
                    for (int s = 0; s < fingers; s++) {
                        int fx = s ? MAXV - x : x, fy = s ? MAXV - y : y;
                        emit(touch, EV_ABS, ABS_MT_SLOT, s);
                        if (pressed == 0) { emit(touch, EV_ABS, ABS_MT_TRACKING_ID, -1); continue; }
                        if (pressed == 1) emit(touch, EV_ABS, ABS_MT_TRACKING_ID, tid + s);
                        emit(touch, EV_ABS, ABS_MT_POSITION_X, fx);
                        emit(touch, EV_ABS, ABS_MT_POSITION_Y, fy);
                        emit(touch, EV_ABS, ABS_MT_TOUCH_MAJOR, 8);
                        emit(touch, EV_ABS, ABS_MT_PRESSURE, 128);
                    }
                    int tool = pinch ? BTN_TOOL_DOUBLETAP : BTN_TOOL_FINGER;
                    if (pressed == 1) { emit(touch, EV_KEY, BTN_TOUCH, 1); emit(touch, EV_KEY, tool, 1); }
                    if (pressed == 0) { emit(touch, EV_KEY, BTN_TOUCH, 0); emit(touch, EV_KEY, tool, 0); down = 0; }
                    emit(touch, EV_ABS, ABS_X, x);
                    emit(touch, EV_ABS, ABS_Y, y);
                    emit(touch, EV_SYN, SYN_REPORT, 0);
                }
                changed = 0; pressed = -1;
            }
        }
    }
}
