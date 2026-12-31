#import <AppKit/AppKit.h>
#import "macdrag.h"

@interface FloppyDragSource : NSObject <NSDraggingSource>
@property(nonatomic, weak) NSView *view;
@end

// AppKit tracks one physical drag at a time. Keep its delegate alive until
// the session finishes, without retaining the originating window.
static FloppyDragSource *currentDrag;

@implementation FloppyDragSource

- (NSDragOperation)draggingSession:(NSDraggingSession *)session
    sourceOperationMaskForDraggingContext:(NSDraggingContext)context {
    return context == NSDraggingContextOutsideApplication
        ? NSDragOperationCopy : NSDragOperationNone;
}

- (void)draggingSession:(NSDraggingSession *)session endedAtPoint:(NSPoint)point
              operation:(NSDragOperation)operation {
    // AppKit consumes the physical release. Windy clears buttons on focus loss,
    // so only the still-focused source view needs a matching mouse-up event.
    NSView *view = self.view;
    NSWindow *window = view.window;
    if (window.isKeyWindow && !(NSEvent.pressedMouseButtons & 1)) {
        NSEvent *release = [NSEvent mouseEventWithType:NSEventTypeLeftMouseUp
            location:[window convertPointFromScreen:point] modifierFlags:0
            timestamp:NSProcessInfo.processInfo.systemUptime
            windowNumber:window.windowNumber context:nil eventNumber:0
            clickCount:1 pressure:0];
        [view mouseUp:release];
    }
    currentDrag = nil;
}

@end

bool floppyDragActive(void) {
    return currentDrag != nil;
}

bool floppyStartDrag(char **paths, int count) {
    @autoreleasepool {
        if (!NSThread.isMainThread || currentDrag || count <= 0)
            return false;
        NSWindow *window = NSApp.mainWindow;
        NSView *view = window.contentView;
        if (!window.isKeyWindow || !view || !(NSEvent.pressedMouseButtons & 1))
            return false;

        // Windy can consume several events between a movement and the draw.
        NSEvent *event = NSApp.currentEvent;
        if (event.window != window || event.type != NSEventTypeLeftMouseDragged) {
            event = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDragged
                location:window.mouseLocationOutsideOfEventStream
                modifierFlags:NSEvent.modifierFlags
                timestamp:NSProcessInfo.processInfo.systemUptime
                windowNumber:window.windowNumber context:nil eventNumber:0
                clickCount:1 pressure:1];
        }

        NSPoint point = [view convertPoint:event.locationInWindow fromView:nil];
        NSRect frame = NSMakeRect(point.x - 18, point.y - 18, 36, 36);
        NSMutableArray *items = [NSMutableArray arrayWithCapacity:count];
        NSImage *icon = nil;
        for (int i = 0; i < count; ++i) {
            NSString *path = @(paths[i]);
            NSURL *url = [NSURL fileURLWithPath:path];
            NSDraggingItem *item = [[NSDraggingItem alloc] initWithPasteboardWriter:url];
            // Only the first few icons in a pile are visible.
            if (i < 4)
                icon = [NSWorkspace.sharedWorkspace iconForFile:path];
            [item setDraggingFrame:frame contents:icon];
            [items addObject:item];
        }

        currentDrag = [FloppyDragSource new];
        currentDrag.view = view;
        NSDraggingSession *session = [view beginDraggingSessionWithItems:items
            event:event source:currentDrag];
        if (!session) {
            currentDrag = nil;
            return false;
        }
        session.draggingFormation = NSDraggingFormationPile;
        session.animatesToStartingPositionsOnCancelOrFail = YES;
        return true;
    }
}
