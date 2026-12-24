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



#import <Cocoa/Cocoa.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@class SWPaintView;
@class SWJNScalingScrollView;
@class SWTool;
@class SWToolbox;
@class SWToolboxController;
@class SWSizeWindowController;
@class SWResizeWindowController;
@class SWJNCenteringClipView;
@class SWJNCanvasContainerView;
@class SWTextToolWindowController;
@class SWSavePanelAccessoryController;
@class SWImageDataSource;
@class SWJNRecorder;

@interface SWDocument : NSDocument
{
	IBOutlet SWPaintView *paintView;
	IBOutlet SWJNScalingScrollView *scrollView;	/* ScrollView containing document */
	
	// The image data
	SWImageDataSource * dataSource;
	
	// A bunch of controllers and one view
	SWToolboxController *toolboxController;
	SWToolbox *toolbox;
	SWJNCenteringClipView *clipView;
	SWJNCanvasContainerView *canvasContainer;	/* Document view: the canvas plus any shirt around it */
	SWTextToolWindowController *textController;
	SWSizeWindowController *sizeController;
	SWResizeWindowController *resizeController;
	SWSavePanelAccessoryController *savePanelAccessoryController;
	
	// Misc other member variables
	NSNotificationCenter *nc;
    
	NSString *currentFileType;

	// Records the drawing for View > Replay Drawing
	SWJNRecorder *recorder;
}

// Properties
@property (readonly) SWToolbox *toolbox;
@property (readonly) SWPaintView *paintView;
@property (readonly) SWJNRecorder *recorder;


// Methods called by menu items
- (IBAction)flipHorizontal:(id)sender;
- (IBAction)flipVertical:(id)sender;
- (IBAction)rotateLeft:(id)sender;
- (IBAction)rotateRight:(id)sender;
- (IBAction)cut:(id)sender;
- (IBAction)copy:(id)sender;
- (IBAction)paste:(id)sender;
- (IBAction)zoomIn:(id)sender;
- (IBAction)zoomOut:(id)sender;
- (IBAction)actualSize:(id)sender;
//- (IBAction)fullScreen:(id)sender;
- (IBAction)crop:(id)sender;
- (IBAction)invertColors:(id)sender;
- (void)showTextSheet:(NSNotification *)n;
- (IBAction)exportImage:(id)sender;
- (IBAction)showReplay:(id)sender;
- (void)undoLevelChanged:(NSNotification *)n;

// Sheets for size!
- (IBAction)raiseSizeSheet:(id)sender;
- (IBAction)raiseResizeSheet:(id)sender;
- (void)setUpPaintView;

// Undo
- (void)handleUndoWithImageData:(NSData *)mainImageData 
						  frame:(NSRect)frame;

// For copy-and-paste
- (void)writeImageToPasteboard:(NSPasteboard *)pb;
// Pastes or drops an image as an editable selection centered on point
- (void)placeImage:(NSImage *)image centeredAt:(NSPoint)point;

+ (void)setWillShowSheet:(BOOL)showSheet;


@end
