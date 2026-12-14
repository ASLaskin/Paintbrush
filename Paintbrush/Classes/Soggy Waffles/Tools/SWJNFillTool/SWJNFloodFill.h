//
//  SWJNFloodFill.h
//  Paintbrush
//
//  Scanline flood fill for the fill tool, kept in C so it stays fast in debug
//  builds. Pixels are 8 bit RGBA, premultiplied, in bitmap data order.
//

#ifndef SWJNFloodFill_h
#define SWJNFloodFill_h

#include <stdint.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Paints `color` over every pixel 4 way connected to (x, y) whose channels
/// are each within `tolerance` of the pixel at (x, y). Returns 1 and the
/// bounding box of the painted pixels, or 0 when the seed is out of bounds or
/// memory runs out (the pixels are then left untouched).
int SWJNFloodFill(uint8_t *pixels, size_t rowBytes, int width, int height,
                  int x, int y, const uint8_t color[4], int tolerance,
                  int *outX, int *outY, int *outW, int *outH);

#ifdef __cplusplus
}
#endif

#endif
