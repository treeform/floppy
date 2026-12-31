// Monitor just the displayed folder. Never recursively scan a volume.
#import <Foundation/Foundation.h>
#include <fcntl.h>
#include <sys/event.h>
#include <unistd.h>

static int watcher = -1;
static int directory = -1;

void floppyWatch(const char *path) {
    if (watcher != -1) close(watcher);
    if (directory != -1) close(directory);
    watcher = directory = -1;
    if (!path) return;
    directory = open(path, O_EVTONLY | O_CLOEXEC);
    if (directory == -1) return;
    watcher = kqueue();
    struct kevent event;
    EV_SET(&event, directory, EVFILT_VNODE, EV_ADD | EV_CLEAR,
           NOTE_WRITE | NOTE_DELETE | NOTE_RENAME | NOTE_REVOKE, 0, NULL);
    if (kevent(watcher, &event, 1, NULL, 0, NULL) == -1) floppyWatch(NULL);
}

bool floppyFolderChanged(void) {
    struct kevent event;
    struct timespec instant = {0, 0};
    return watcher != -1 && kevent(watcher, NULL, 0, &event, 1, &instant) > 0;
}
