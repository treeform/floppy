#import <AppKit/AppKit.h>

// Keep AppKit callbacks independent of the Nim render loop.
static NSMenu *menu;
static int pending;

@interface FloppyMenus : NSObject
@end
@implementation FloppyMenus
+ (void)choose:(NSMenuItem *)item {
    if (!NSApp.modalWindow) pending = (int)item.tag;
}
@end

void floppyStartMenu(const char *title) {
    @autoreleasepool {
        menu = [[NSMenu alloc] initWithTitle:title ? @(title) : @""];
        menu.autoenablesItems = NO;
        if (title) {
            if ([menu.title isEqualToString:@"File"]) {
                // Windy may not yet have a key window at startup.
                for (NSWindow *window in NSApp.windows) {
                    if (window.styleMask & NSWindowStyleMaskResizable)
                        window.contentMinSize = NSMakeSize(400, 300);
                }
            }
            NSMenuItem *root = [NSApp.mainMenu addItemWithTitle:menu.title
                                                         action:nil keyEquivalent:@""];
            root.submenu = menu;
        }
    }
}

void floppyAddMenuItem(int command, const char *title, const char *key, int shortcut) {
    @autoreleasepool {
        if (!command) {
            [menu addItem:NSMenuItem.separatorItem];
            return;
        }
        NSMenuItem *item = [menu addItemWithTitle:@(title) action:@selector(choose:)
                                   keyEquivalent:@(key)];
        item.target = FloppyMenus.class;
        item.tag = command;
        // See Shortcut in macmenus.nim.
        const NSEventModifierFlags masks[] = {
            NSEventModifierFlagCommand,
            NSEventModifierFlagCommand | NSEventModifierFlagShift,
            NSEventModifierFlagCommand | NSEventModifierFlagOption,
            0
        };
        item.keyEquivalentModifierMask = masks[shortcut];
    }
}

void floppyUpdateItem(int command, int enabled, int checked) {
    @autoreleasepool {
        for (NSMenuItem *root in NSApp.mainMenu.itemArray) {
            NSMenuItem *item = [root.submenu itemWithTag:command];
            if (!item) continue;
            if (item.enabled != enabled) item.enabled = enabled;
            if (item.state != checked) item.state = checked;
            break;
        }
    }
}

int floppyPendingCommand(void) {
    int result = pending;
    pending = 0;
    return result;
}

int floppyPopMenu(void) {
    @autoreleasepool {
        pending = 0;
        [menu popUpMenuPositioningItem:nil atLocation:NSEvent.mouseLocation inView:nil];
        menu = nil;
        return floppyPendingCommand();
    }
}

// AppKit processes menu key equivalents directly in its modal event loop.
// Leave Space and Return to the alert, and route edits to its field editor.
static NSModalResponse runPrompt(NSAlert *alert) {
    NSMenu *edit = [[NSMenu alloc] initWithTitle:@"Edit"];
    [edit addItemWithTitle:@"Undo" action:@selector(undo:) keyEquivalent:@"z"];
    [edit addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
    [edit addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
    [edit addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
    [edit addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
    NSMutableDictionary<NSString *, NSMenu *> *saved = [NSMutableDictionary dictionary];
    for (NSString *name in @[@"File", @"Edit", @"View", @"Go"]) {
        NSMenuItem *root = [NSApp.mainMenu itemWithTitle:name];
        saved[name] = root.submenu;
        root.submenu = [name isEqualToString:@"Edit"] ? edit :
            [[NSMenu alloc] initWithTitle:name];
    }
    @try {
        return [alert runModal];
    } @finally {
        for (NSString *name in saved)
            [NSApp.mainMenu itemWithTitle:name].submenu = saved[name];
        pending = 0;
    }
}

char *floppyPrompt(const char *title, const char *initial) {
    @autoreleasepool {
        NSAlert *alert = [NSAlert new];
        alert.messageText = @(title);
        [alert addButtonWithTitle:@"OK"];
        [alert addButtonWithTitle:@"Cancel"];
        NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 320, 24)];
        field.stringValue = @(initial);
        alert.accessoryView = field;
        alert.window.initialFirstResponder = field;
        if (runPrompt(alert) != NSAlertFirstButtonReturn) return NULL;
        return strdup(field.stringValue.UTF8String);
    }
}

int floppyConfirmTrash(const char *name, int count) {
    @autoreleasepool {
        NSAlert *alert = [NSAlert new];
        alert.messageText = count == 1
            ? [NSString stringWithFormat:@"Move “%@” to the Trash?", @(name)]
            : [NSString stringWithFormat:@"Move %d items to the Trash?", count];
        [alert addButtonWithTitle:@"Cancel"];
        NSButton *trash = [alert addButtonWithTitle:@"Move to Trash"];
        if (@available(macOS 11.0, *)) trash.hasDestructiveAction = YES;
        return runPrompt(alert) == NSAlertSecondButtonReturn;
    }
}
