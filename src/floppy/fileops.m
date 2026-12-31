#import <AppKit/AppKit.h>
#import "fileops.h"

static NSURL *fileURL(const char *path) {
    return [NSURL fileURLWithPath:[NSString stringWithUTF8String:path]];
}

static char *failure(NSError *error) {
    return strdup(error.localizedDescription.UTF8String ?: "File operation failed.");
}

char *floppyTransfer(const char *source, const char *destination, int move) {
    @autoreleasepool {
        NSFileManager *files = [NSFileManager defaultManager];
        NSURL *from = fileURL(source), *to = fileURL(destination);
        NSError *error = nil;
        BOOL ok = move ? [files moveItemAtURL:from toURL:to error:&error]
                       : [files copyItemAtURL:from toURL:to error:&error];
        return ok ? NULL : failure(error);
    }
}

char *floppyTrash(const char *path) {
    @autoreleasepool {
        NSError *error = nil;
        BOOL ok = [[NSFileManager defaultManager] trashItemAtURL:fileURL(path)
                                                resultingItemURL:nil error:&error];
        return ok ? NULL : failure(error);
    }
}

char *floppyOpen(const char *path) {
    @autoreleasepool {
        return [[NSWorkspace sharedWorkspace] openURL:fileURL(path)]
             ? NULL : strdup("No application could open this item.");
    }
}

void floppyReveal(char **paths, int count) {
    @autoreleasepool {
        NSMutableArray<NSURL *> *urls = [NSMutableArray arrayWithCapacity:count];
        for (int i = 0; i < count; ++i)
            [urls addObject:fileURL(paths[i])];
        [[NSWorkspace sharedWorkspace] activateFileViewerSelectingURLs:urls];
    }
}

char *floppyWriteClipboard(char **paths, int count) {
    @autoreleasepool {
        NSMutableArray<NSURL *> *urls = [NSMutableArray arrayWithCapacity:count];
        for (int i = 0; i < count; ++i)
            [urls addObject:fileURL(paths[i])];
        NSPasteboard *board = NSPasteboard.generalPasteboard;
        [board clearContents];
        return [board writeObjects:urls]
             ? NULL : strdup("Could not copy the selected items to the clipboard.");
    }
}

void floppyReadClipboard(void *context, void (*receive)(void *, char *)) {
    @autoreleasepool {
        NSArray<NSURL *> *urls = [NSPasteboard.generalPasteboard
            readObjectsForClasses:@[NSURL.class]
                          options:@{NSPasteboardURLReadingFileURLsOnlyKey: @YES}];
        for (NSURL *url in urls) {
            NSString *path = url.path;
            if (url.isFileURL && path.isAbsolutePath)
                receive(context, (char *)path.UTF8String);
        }
    }
}
