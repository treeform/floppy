#import <Foundation/Foundation.h>

// Keep Foundation objects inside the enumeration thread's autorelease pool.
// The callback copies each name before the pool drains.
typedef void (*FloppyEntry)(void *, const char *, bool, int64_t, int64_t);

char *floppyReadDirectory(const char *path, bool showHidden, void *context,
                          FloppyEntry append) {
    @autoreleasepool {
        NSURL *folder = [NSURL fileURLWithPath:@(path) isDirectory:YES];
        NSArray *keys = @[NSURLIsDirectoryKey, NSURLIsPackageKey,
                          NSURLIsSymbolicLinkKey, NSURLFileSizeKey,
                          NSURLContentModificationDateKey];
        NSError *error = nil;
        NSArray<NSURL *> *urls = [NSFileManager.defaultManager
            contentsOfDirectoryAtURL:folder
           includingPropertiesForKeys:keys
                              options:showHidden ? 0 : NSDirectoryEnumerationSkipsHiddenFiles
                                error:&error];
        if (!urls) {
            return strdup(error.localizedDescription.UTF8String ?: "Cannot open folder.");
        }

        for (NSURL *url in urls) {
            @autoreleasepool {
                NSNumber *link, *directory, *package, *bytes;
                NSDate *modified;
                [url getResourceValue:&link forKey:NSURLIsSymbolicLinkKey error:nil];
                // Follow for navigation only. File operations must act on the link.
                NSURL *target = link.boolValue ? url.URLByResolvingSymlinksInPath : url;
                [target getResourceValue:&directory forKey:NSURLIsDirectoryKey error:nil];
                if (directory.boolValue) {
                    [target getResourceValue:&package forKey:NSURLIsPackageKey error:nil];
                } else {
                    [url getResourceValue:&bytes forKey:NSURLFileSizeKey error:nil];
                }
                [url getResourceValue:&modified forKey:NSURLContentModificationDateKey error:nil];
                bool folder = directory.boolValue && !package.boolValue &&
                    ![target.pathExtension.lowercaseString isEqualToString:@"app"];
                append(context, url.lastPathComponent.UTF8String, folder,
                       folder ? 0 : (bytes ? bytes.longLongValue : -1),
                       (int64_t)modified.timeIntervalSince1970);
            }
        }
        return NULL;
    }
}

int floppyCompareNames(const char *left, const char *right) {
    @autoreleasepool {
        return (int)[@(left) localizedStandardCompare:@(right)];
    }
}

bool floppyMatches(const char *name, const char *filter) {
    @autoreleasepool {
        return [@(name) localizedStandardContainsString:@(filter)];
    }
}
