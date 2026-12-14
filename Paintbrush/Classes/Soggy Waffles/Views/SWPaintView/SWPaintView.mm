/**
 * Paintbrush
 * Copyright (C) 2007-2019  Michael Schreiber
 * 
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 * 
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 * 
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <http://www.gnu.org/licenses/>.
 */


#import "SWImageTools.h"
#import "SWPaintView.h"
#import "SWToolList.h"
#import "SWToolbox.h"
#import "SWToolboxController.h"
#import "SWAppController.h"
#import "SWDocument.h"
#import "SWImageDataSource.h"

#import "Paintbrush-Swift.h"

@implementation SWPaintView

- (void)preparePaintViewWithDataSource:(SWImageDataSource *)ds
							   toolbox:(SWToolbox *)tb
{
	NSAssert(!dataSource, @"No data source when preparing PaintView!");
	NSAssert(!toolbox, @"No toolbox when preparing PainView!");
	dataSource = ds; // Hold on to it!
	toolbox = tb; // This one too!
	
	// First things first: make sure we are the right size!
	NSRect frameRect = NSMakeRect(0.0, 0.0, [ds size].width, [ds size].height);
	[self setFrame:frameRect];
	
	toolboxController = [SWToolboxController sharedToolboxPanelController];
	isPayingAttention = YES;
		
	// Tracking area: see updateTrackingAreas
	[self updateTrackingAreas];
	[[self window] setAcceptsMouseMovedEvents:YES];
		
	// Grid related
	showsGrid = NO;
	gridSpacing = 1;
	gridColor = [NSColor gridColor];
	
	// Ensure the correct cursor is displayed when opening a new document
    // [self cursorUpdate:[NSApp currentEvent]];
	
	// Drop images (files or image data) onto the canvas
	[self registerForDraggedTypes:@[NSPasteboardTypeFileURL, NSPasteboardTypeTIFF, NSPasteboardTypePNG]];
	
	[self setNeedsDisplay:YES];	
}


- (void)updateTrackingAreas
{
	for (NSTrackingArea *area in [self trackingAreas])
		[self removeTrackingArea:area];

	[self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
													   options:NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited
							| NSTrackingEnabledDuringMouseDrag | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect
														 owner:self
													  userInfo:nil]];
	[super updateTrackingAreas];
}


// Take keyboard focus as soon as the canvas is on screen, so shortcuts work without a click first
- (void)viewDidMoveToWindow
{
	[super viewDidMoveToWindow];
	[[self window] setAcceptsMouseMovedEvents:YES];
	[[self window] makeFirstResponder:self];
}


- (void)dealloc
{
	[[NSNotificationCenter defaultCenter] removeObserver:self];
	[[self undoManager] removeAllActions];
}


- (NSRect)calculateWindowBounds:(NSRect)frameRect
{
	// Set the window's maximum size to the size of the screen
	// Does not seem to work all the time
	NSRect screenRect = [[NSScreen mainScreen] frame];
	
	// Center the shrunken/enlarged window with respect to its initial location
	NSRect tempRect = [[super window] frameRectForContentRect:frameRect];
	NSPoint newOrigin = [[super window] frame].origin;
	
    // TODO: (jarrodnorwell) check this
    tempRect.size.width += [NSScroller scrollerWidthForControlSize:NSControlSizeRegular scrollerStyle:[NSScroller preferredScrollerStyle]]; // [NSScroller scrollerWidth];
    tempRect.size.height += [NSScroller scrollerWidthForControlSize:NSControlSizeRegular scrollerStyle:[NSScroller preferredScrollerStyle]]; // [NSScroller scrollerWidth];
	
	newOrigin.y += floor(0.5 * ([[super window] frame].size.height - tempRect.size.height));
	newOrigin.x += floor(0.5 * ([[super window] frame].size.width - tempRect.size.width));
	tempRect.origin = newOrigin;
	
	// Ensures that the document is never wider than the screen
	tempRect.size.width = MIN(screenRect.size.width, tempRect.size.width);
	
	// Assert some minimum and maximum values!
	tempRect.size.width = MAX([[super window] minSize].width, tempRect.size.width);
	tempRect.size.height = MAX([[super window] minSize].height, tempRect.size.height);
	
	tempRect.origin.x = MAX(tempRect.origin.x, 0);
	
	return tempRect;
}


- (void)drawRect:(NSRect)rect
{
	if (rect.size.width != 0 && rect.size.height != 0)
	{
		[NSGraphicsContext saveGraphicsState];

		// If you don't do this, the image looks blurry when zoomed in
		[[NSGraphicsContext currentContext] setImageInterpolation:NSImageInterpolationNone];
        CGContextRef cgContext = [[NSGraphicsContext currentContext] CGContext];
		NSBitmapImageRep *mainImage = [dataSource mainImage];
		NSBitmapImageRep *bufferImage = [dataSource bufferImage];
		
		//CGContextBeginTransparencyLayer(cgContext, NULL);
		
		// Draw the NSBitmapImageRep to the view
		if (mainImage) 
			CGContextDrawImage(cgContext, NSRectToCGRect([self bounds]), [mainImage CGImage]);
		
		// If there's an overlay image being used at the moment, draw it
		if (bufferImage) 
		{
			NSRect rect = (NSRect){ NSZeroPoint, [bufferImage size] };
			CGContextDrawImage(cgContext, NSRectToCGRect(rect), [bufferImage CGImage]);
		}
		
		//CGContextEndTransparencyLayer(cgContext);
		
		[self drawEraserRing];

		// Tool UI such as the handles on a just placed line or text
		[NSGraphicsContext saveGraphicsState];
		[[NSGraphicsContext currentContext] setShouldAntialias:YES];
		[toolbox.currentTool drawOverlayWithScale:[self viewScale]];
		[NSGraphicsContext restoreGraphicsState];

		// If the grid is turned on, draw that too (but only after everything else!
		if (showsGrid && [self viewScale] > 2.0)
		{
			[gridColor set];
			[[NSGraphicsContext currentContext] setShouldAntialias:NO];
			[[self gridInRect:[self bounds]] stroke];
		}
		
		[NSGraphicsContext restoreGraphicsState];
	}
}


#pragma mark Eraser ring

- (CGFloat)viewScale
{
	id scrollView = [self enclosingScrollView];
	if ([scrollView isKindOfClass:[SWJNScalingScrollView class]])
		return MAX([(SWJNScalingScrollView *)scrollView scale], 0.01);
	return 1.0;
}


- (BOOL)showsEraserRing
{
	return isHovering && [toolbox.currentTool isKindOfClass:[SWJNEraserTool class]];
}


// Area covered by the ring, padded for its outline
- (NSRect)eraserRingRectAt:(NSPoint)point
{
	CGFloat radius = MAX(toolbox.currentTool.effectiveWidth, 1.0) / 2.0;
	CGFloat pad = 3.0 / [self viewScale];
	return NSInsetRect(NSMakeRect(point.x, point.y, 0, 0), -(radius + pad), -(radius + pad));
}


// Outline of the area the eraser will clear, centered on the pointer
- (void)drawEraserRing
{
	if (![self showsEraserRing])
		return;

	CGFloat diameter = MAX(toolbox.currentTool.effectiveWidth, 1.0);
	NSRect circle = NSMakeRect(hoverPoint.x - diameter / 2.0, hoverPoint.y - diameter / 2.0, diameter, diameter);
	NSBezierPath *ring = [NSBezierPath bezierPathWithOvalInRect:circle];
	CGFloat onePixel = 1.0 / [self viewScale];

	// Light halo under a dark line, so the ring reads on any color
	[[NSGraphicsContext currentContext] setShouldAntialias:YES];
	[ring setLineWidth:3.0 * onePixel];
	[[NSColor colorWithWhite:1.0 alpha:0.8] setStroke];
	[ring stroke];
	[ring setLineWidth:1.0 * onePixel];
	[[NSColor colorWithWhite:0.0 alpha:0.85] setStroke];
	[ring stroke];
}


// Moves the ring, repainting only where it was and where it is now
- (void)moveHoverTo:(NSPoint)point
{
	if (isHovering)
		[self setNeedsDisplayInRect:[self eraserRingRectAt:hoverPoint]];
	hoverPoint = point;
	isHovering = YES;
	[self setNeedsDisplayInRect:[self eraserRingRectAt:hoverPoint]];
}


- (void)mouseEntered:(NSEvent *)event
{
	NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];
	[self moveHoverTo:NSMakePoint(floor(p.x) + 0.5, floor(p.y) + 0.5)];
}


- (void)mouseExited:(NSEvent *)event
{
	if (isHovering)
		[self setNeedsDisplayInRect:[self eraserRingRectAt:hoverPoint]];
	isHovering = NO;
}


+ (NSMenu *)defaultMenu 
{
	//NSMenu *theMenu = [super initWithWindowNibName:@"Preferences"];
    NSMenu *theMenu = [[NSMenu alloc] initWithTitle:@""];
    [theMenu insertItemWithTitle:NSLocalizedString(@"Cut", @"Cut the selection") 
						  action:@selector(cut:) 
				   keyEquivalent:@"" 
						 atIndex:0];
    [theMenu insertItemWithTitle:NSLocalizedString(@"Copy", @"Copy the selection") 
						  action:@selector(copy:) 
				   keyEquivalent:@"" 
						 atIndex:1];
    [theMenu insertItemWithTitle:NSLocalizedString(@"Paste", @"Paste the contents of the clipboard") 
						  action:@selector(paste:) 
				   keyEquivalent:@"" 
						 atIndex:2];
	[theMenu insertItem:[NSMenuItem separatorItem] 
				atIndex:3];
    [theMenu insertItemWithTitle:NSLocalizedString(@"Zoom In", @"Increase the zoom level")
						  action:@selector(zoomIn:) 
				   keyEquivalent:@"" 
						 atIndex:4];
    [theMenu insertItemWithTitle:NSLocalizedString(@"Zoom Out", @"Decrese the zoom level")
						  action:@selector(zoomOut:)
				   keyEquivalent:@"" 
						 atIndex:5];
    [theMenu insertItemWithTitle:NSLocalizedString(@"Actual Size", @"Restore the zoom level to 100%")
						  action:@selector(actualSize:) 
				   keyEquivalent:@"" 
						 atIndex:6];
    return theMenu;
}


#pragma mark Mouse/keyboard events: the cornerstone of the drawing process

////////////////////////////////////////////////////////////////////////////////
//////////		Mouse/keyboard events: the cornerstone of the drawing process
////////////////////////////////////////////////////////////////////////////////


- (void)mouseDown:(NSEvent *)event
{
	isPayingAttention = YES;
	[[self recordingDocument].recorder beginGesture];
	NSPoint p = [event locationInWindow];
	NSPoint downPoint = [self convertPoint:p fromView:nil];
	
	// Necessary for when the view is zoomed above 100%
	currentPoint.x = floor(downPoint.x);
	currentPoint.y = floor(downPoint.y);

    toolbox.currentTool.savedPoint = currentPoint;
	// [[toolbox currentTool] setSavedPoint:currentPoint];
	
	// If it's shifted, do something about it
	toolbox.currentTool.flags = event.modifierFlags;
    void([toolbox.currentTool performDrawFrom:currentPoint
                                           on:dataSource.mainImage and:dataSource.bufferImage
                                          for:SWJNMouseEventDown]);
	
	[self setNeedsDisplayInRect:toolbox.currentTool.invalidRect];
}

- (void)mouseDragged:(NSEvent *)event
{
	if (isPayingAttention) 
	{
		NSPoint p = [event locationInWindow];
		NSPoint dragPoint = [self convertPoint:p fromView:nil];
		
		// Necessary for when the view is zoomed above 100%
		currentPoint.x = floor(dragPoint.x);
		currentPoint.y = floor(dragPoint.y);
		
		toolbox.currentTool.flags = event.modifierFlags;
        void([toolbox.currentTool performDrawFrom:currentPoint
                                               on:dataSource.mainImage and:dataSource.bufferImage
                                              for:SWJNMouseEventDragged]);
		
		[self setNeedsDisplayInRect:toolbox.currentTool.invalidRect];
		[self moveHoverTo:NSMakePoint(currentPoint.x + 0.5, currentPoint.y + 0.5)];
	}
}

- (void)mouseUp:(NSEvent *)event
{
	if (isPayingAttention) 
	{
		NSPoint p = [event locationInWindow];
		NSPoint upPoint = [self convertPoint:p fromView:nil];
		
		// Necessary for when the view is zoomed above 100%
		currentPoint.x = floor(upPoint.x);
		currentPoint.y = floor(upPoint.y);
        toolbox.currentTool.flags = event.modifierFlags;
        NSBezierPath *path = [toolbox.currentTool performDrawFrom:currentPoint
                                                               on:dataSource.mainImage and:dataSource.bufferImage
                                                              for:SWJNMouseEventUp];
		
		if (path) {
			expPath = path;
		}
		
		[self setNeedsDisplayInRect:[[toolbox currentTool] invalidRect]];
	}
}

// We want right-clicks to result in the use of the background color
- (void)rightMouseDown:(NSEvent *)theEvent
{
	NSUInteger flags = [theEvent modifierFlags] | (toolbox.currentTool.showContextualMenu ? NSEventModifierFlagControl : NSEventModifierFlagOption);
	
    NSEvent *modifiedEvent = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown
												location:[theEvent locationInWindow] 
										   modifierFlags:flags
											   timestamp:[theEvent timestamp]
											windowNumber:[theEvent windowNumber]
												 context:[NSGraphicsContext currentContext]
											 eventNumber:[theEvent eventNumber]
											  clickCount:[theEvent clickCount]
												pressure:[theEvent pressure]];
	[NSApp postEvent:modifiedEvent atStart:YES];
}

- (void)rightMouseDragged:(NSEvent *)theEvent
{
	NSUInteger flags = [theEvent modifierFlags] | (toolbox.currentTool.showContextualMenu ? NSEventModifierFlagControl : NSEventModifierFlagOption);
	
    NSEvent *modifiedEvent = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDragged
												location:[theEvent locationInWindow] 
										   modifierFlags:flags
											   timestamp:[theEvent timestamp]
											windowNumber:[theEvent windowNumber]
												 context:[NSGraphicsContext currentContext]
											 eventNumber:[theEvent eventNumber]
											  clickCount:[theEvent clickCount]
												pressure:[theEvent pressure]];
	[NSApp postEvent:modifiedEvent atStart:YES];
}

- (void)rightMouseUp:(NSEvent *)theEvent
{
	NSUInteger flags = [theEvent modifierFlags] | (toolbox.currentTool.showContextualMenu ? NSEventModifierFlagControl : NSEventModifierFlagOption);
	
    NSEvent *modifiedEvent = [NSEvent mouseEventWithType:NSEventTypeLeftMouseUp
												location:[theEvent locationInWindow] 
										   modifierFlags:flags
											   timestamp:[theEvent timestamp]
											windowNumber:[theEvent windowNumber]
												 context:[NSGraphicsContext currentContext]
											 eventNumber:[theEvent eventNumber]
											  clickCount:[theEvent clickCount]
												pressure:[theEvent pressure]];
	[NSApp postEvent:modifiedEvent atStart:YES];
}


// Currently only necessary for the text tool, but we'll see where we go with it
- (void)mouseMoved:(NSEvent *)event
{
	NSPoint p = [event locationInWindow];
	NSPoint motionPoint = [self convertPoint:p fromView:nil];
	
	// Necessary for when the view is zoomed above 100%
	motionPoint.x = floor(motionPoint.x) + 0.5;
	motionPoint.y = floor(motionPoint.y) + 0.5;	
	[toolbox.currentTool mouseDidMoveTo:motionPoint];
	[self moveHoverTo:motionPoint];
}


// Overridden to set the correct cursor
/*
- (void)cursorUpdate:(NSEvent *)event
{
	if (toolbox && [toolbox currentTool]) 
	{
		NSCursor *cursor = [[toolbox currentTool] cursor];
		[(NSClipView *)[self superview] setDocumentCursor:cursor];
		[cursor push];
	}
	else
		[super cursorUpdate:event];
}
 */


// Handles keyboard events
- (void)keyDown:(NSEvent *)event
{
	// Escape key
	if ([event keyCode] == 53) 
	{
		isPayingAttention = NO;
		[toolbox finaliseForCurrentTool];
        // [[SWJNImageTools shared] clearWithImage:dataSource.bufferImage in:NSZeroRect];
		[SWImageTools clearImage:[dataSource bufferImage]];
		[self setNeedsDisplay:YES];
	} 
	else if ([event keyCode] == 36 || [event keyCode] == 76)
	{
		// Return and Enter: commit whatever the tool has pending (placed line or text)
		[toolbox finaliseForCurrentTool];
		[self setNeedsDisplay:YES];
	}
	else if ([event keyCode] == 51 || [event keyCode] == 117) 
	{
		// Delete keys (back and forward)
		[self clearOverlay];
	} 
	else if ([self handleArrowKey:event])
	{
		// Nudged the placed selection, line or text
	}
	else if ([self handleShortcut:event])
	{
		// Handled: size or palette key
	}
	else
	{
		[[[toolboxController window] contentView] keyDown:event];
	}
}


// Arrow keys move whatever is placed by 1 pixel (10 with Shift).
// With nothing placed they pan the view instead (further with Shift).
- (BOOL)handleArrowKey:(NSEvent *)event
{
	CGFloat dx = 0, dy = 0;
	switch ([event keyCode]) {
		case 123: dx = -1; break;
		case 124: dx = 1; break;
		case 125: dy = 1; break;
		case 126: dy = -1; break;
		default: return NO;
	}
	BOOL shift = ([event modifierFlags] & NSEventModifierFlagShift) != 0;

	CGFloat nudge = shift ? 10 : 1;
	if ([toolbox.currentTool nudgeWithDx:dx * nudge dy:dy * nudge]) {
		[self setNeedsDisplay:YES];
		return YES;
	}

	SWJNScalingScrollView *scrollView = (SWJNScalingScrollView *)[self enclosingScrollView];
	if (![scrollView isKindOfClass:[SWJNScalingScrollView class]])
		return NO;
	CGFloat pan = shift ? 200 : 40; // screen points
	[scrollView panByX:dx * pan y:dy * pan];
	return YES;
}


#pragma mark Recording

// The document this view draws, for the drawing recorder
- (SWDocument *)recordingDocument
{
	return document ?: [[[self window] windowController] document];
}


// Every change to the picture asks for a redraw, so the recorder looks there
- (void)setNeedsDisplayInRect:(NSRect)rect
{
	[super setNeedsDisplayInRect:rect];
	[[self recordingDocument].recorder noteDirty:rect];
}


- (void)setNeedsDisplay:(BOOL)flag
{
	[super setNeedsDisplay:flag];
	if (flag)
		[[self recordingDocument].recorder noteDirty:[self bounds]];
}


#pragma mark Drag and drop

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender
{
	return [SWJNImageImport canReadFrom:[sender draggingPasteboard]] ? NSDragOperationCopy : NSDragOperationNone;
}


- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender
{
	NSImage *image = [SWJNImageImport imageFrom:[sender draggingPasteboard]];
	SWDocument *document = [[[self window] windowController] document];
	if (!image || !document)
		return NO;

	NSPoint point = [self convertPoint:[sender draggingLocation] fromView:nil];
	[document placeImage:image centeredAt:point];
	[[self window] makeKeyAndOrderFront:self];
	[[self window] makeFirstResponder:self];
	return YES;
}


// Single key shortcuts: + and - change size, 1 to 5 pick a palette color,
// Q brush, W eraser, E zoom, M shows or hides the toolbox, H the shortcuts.
// Keep SWJNShortcutsPanel in step when changing these.
// Command combos are left for the menus (Command + and - zoom).
- (BOOL)handleShortcut:(NSEvent *)event
{
	NSEventModifierFlags blocking = NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagOption;
	if ([event modifierFlags] & blocking)
		return NO;

	NSString *chars = [event charactersIgnoringModifiers];
	if ([chars length] != 1)
		return NO;
	unichar c = [chars characterAtIndex:0];

	if (c == '+' || c == '=' || c == '-' || c == '_') {
		NSInteger step = (c == '-' || c == '_') ? -1 : 1;
		NSInteger size = MIN(MAX([toolboxController lineWidthDisplay] + step, 1), 10);
		[toolboxController setLineWidthDisplay:size];
		[self setNeedsDisplay:YES];
		return YES;
	}

	switch (c) {
		case 'q': case 'Q':
			[toolboxController changeCurrentToolWithString:@"Brush"];
			return YES;
		case 'w': case 'W':
			[toolboxController changeCurrentToolWithString:@"Eraser"];
			return YES;
		case 'e': case 'E':
			[toolboxController changeCurrentToolWithString:@"Zoom"];
			return YES;
		case 'f': case 'F':
			[toolboxController changeCurrentToolWithString:@"Fill"];
			return YES;
		case 'm': case 'M':
			if ([[toolboxController window] isVisible])
				[toolboxController close];
			else
				[toolboxController showWindow:self];
			return YES;
		case 'h': case 'H':
			[[SWJNShortcutsPanelController shared] toggle];
			return YES;
	}

	if (c >= '1' && c <= '5') {
		[[toolboxController toolboxView] selectPaletteIndex:(NSInteger)(c - '1')];
		return YES;
	}

	return NO;
}


#pragma mark MyDocument tells PaintView this information from the Toolbox

////////////////////////////////////////////////////////////////////////////////
//////////		MyDocument tells PaintView this information from the Toolbox
////////////////////////////////////////////////////////////////////////////////


- (void)setBackgroundColor:(NSColor *)color
{
	backgroundColor = color;
}


////////////////////////////////////////////////////////////////////////////////
//////////      Grid-Related Methods
////////////////////////////////////////////////////////////////////////////////


// Generates the NSBezeierPath used as the grid
- (NSBezierPath *)gridInRect:(NSRect)rect
{
    NSUInteger curLine, endLine;
    NSBezierPath *gridPath = [NSBezierPath bezierPath];
	
    // Columns
    curLine = ceil((NSMinX(rect)) / gridSpacing) + 1;
    endLine = ceil((NSMaxX(rect)) / gridSpacing) - 1;
    for (; curLine<=endLine; curLine++) {
        [gridPath moveToPoint:NSMakePoint((curLine * gridSpacing), NSMinY(rect))];
        [gridPath lineToPoint:NSMakePoint((curLine * gridSpacing), NSMaxY(rect))];
    }
	
    // Rows
    curLine = ceil((NSMinY(rect)) / gridSpacing) + 1;
    endLine = ceil((NSMaxY(rect)) / gridSpacing) - 1;
    for (; curLine<=endLine; curLine++) {
        [gridPath moveToPoint:NSMakePoint(NSMinX(rect), (curLine * gridSpacing))];
        [gridPath lineToPoint:NSMakePoint(NSMaxX(rect), (curLine * gridSpacing))];
    }
	
    //[gridPath setLineWidth:0.5];
    [gridPath setLineWidth:(1.0 / [self viewScale])];
    //[gridPath stroke];
	return gridPath;
}

// Switch the grid, if it isn't already the same as the parameter
- (void)setShowsGrid:(BOOL)shouldShowGrid 
{
	if (shouldShowGrid != showsGrid) {
		showsGrid = !showsGrid;
		[self setNeedsDisplay:YES];
	}
}

// Change the spacing of the grid, based off the slider in the GridController
- (void)setGridSpacing:(CGFloat)newGridSpacing 
{
	if (gridSpacing != newGridSpacing) {
		gridSpacing = newGridSpacing;
		[self setNeedsDisplay: YES];
	}
}

// Change the color of the grid from the default gray
- (void)setGridColor:(NSColor *)newGridColor 
{
	gridColor = newGridColor;
	[self setNeedsDisplay: YES];
}

// Should the grid be shown? Hmm...
- (BOOL)showsGrid 
{
	return showsGrid;
}

// Returns the spacing of the grid
- (CGFloat)gridSpacing 
{
	return gridSpacing;
}

// If there is a grid color, return it... otherwise, go with light gray
- (NSColor *)gridColor 
{
	return gridColor;
}

#pragma mark Miscellaneous

////////////////////////////////////////////////////////////////////////////////
//////////		Miscellaneous
////////////////////////////////////////////////////////////////////////////////


// Releases the overlay image, then tells the tool about it
- (void)clearOverlay
{
    // [[SWJNImageTools shared] clearWithImage:dataSource.bufferImage in:NSZeroRect];
	[SWImageTools clearImage:[dataSource bufferImage]];
	[toolbox.currentTool deleteKey];
	[toolbox finaliseForCurrentTool];
	[self setNeedsDisplay:YES];
}

// Tells the mainImage to refresh itself. Can be called from anywhere in the application.
- (void)refreshImage:(id)sender
{
	if (sender)
		[self setNeedsDisplayInRect:[sender invalidRect]];
	else
		[self setNeedsDisplay:YES];
}


// Doesn't work...?
//- (NSPoint)currentMouseLocation
//{
//	// Get the point in screen coordinates
//	NSPoint screenCoord = [NSEvent mouseLocation];
//	
//	// Convert it to base coordinates
//	NSPoint baseCoord = [[self window] convertScreenToBase:screenCoord];
//	
//	// Convert it to view coordinates and return
//	NSPoint viewCoord = [self convertPointFromBase:baseCoord];
//	return viewCoord;
//}


// We can't promise we're opaque!
- (BOOL)isOpaque
{
	return NO;
}


// Necessary to allow keyboard events and stuff
- (BOOL)acceptsFirstResponder
{
	return YES;
}


- (BOOL)isFlipped
{
	return YES;
}

@end
