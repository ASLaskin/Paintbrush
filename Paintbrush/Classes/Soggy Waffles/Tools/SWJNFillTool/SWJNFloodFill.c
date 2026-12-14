//
//  SWJNFloodFill.c
//  Paintbrush
//

#include "SWJNFloodFill.h"
#include <stdlib.h>
#include <string.h>

typedef struct { int x, y; } SWJNSeed;

typedef struct {
    SWJNSeed *items;
    size_t count, capacity;
} SWJNSeedStack;

static int SWJNPush(SWJNSeedStack *stack, int x, int y)
{
    if (stack->count == stack->capacity) {
        size_t capacity = stack->capacity ? stack->capacity * 2 : 1024;
        SWJNSeed *items = realloc(stack->items, capacity * sizeof(SWJNSeed));
        if (!items)
            return 0;
        stack->items = items;
        stack->capacity = capacity;
    }
    stack->items[stack->count++] = (SWJNSeed){x, y};
    return 1;
}

static inline int SWJNNear(const uint8_t *a, const uint8_t *b, int tolerance)
{
    for (int i = 0; i < 4; i++) {
        int d = (int)a[i] - (int)b[i];
        if (d > tolerance || -d > tolerance)
            return 0;
    }
    return 1;
}

int SWJNFloodFill(uint8_t *pixels, size_t rowBytes, int width, int height,
                  int x, int y, const uint8_t color[4], int tolerance,
                  int *outX, int *outY, int *outW, int *outH)
{
    if (x < 0 || y < 0 || x >= width || y >= height)
        return 0;

    uint8_t target[4];
    memcpy(target, pixels + (size_t)y * rowBytes + (size_t)x * 4, 4);

    // Painted pixels may still be near the target color, so track them apart
    uint8_t *visited = calloc((size_t)width * (size_t)height, 1);
    if (!visited)
        return 0;

    #define MATCHES(px, py) (!visited[(size_t)(py) * width + (px)] && \
        SWJNNear(pixels + (size_t)(py) * rowBytes + (size_t)(px) * 4, target, tolerance))

    SWJNSeedStack stack = {0};
    int ok = SWJNPush(&stack, x, y);
    int minX = x, maxX = x, minY = y, maxY = y;

    while (ok && stack.count > 0) {
        SWJNSeed seed = stack.items[--stack.count];
        if (!MATCHES(seed.x, seed.y))
            continue;

        int left = seed.x, right = seed.x;
        while (left > 0 && MATCHES(left - 1, seed.y))
            left--;
        while (right < width - 1 && MATCHES(right + 1, seed.y))
            right++;

        uint8_t *row = pixels + (size_t)seed.y * rowBytes;
        for (int i = left; i <= right; i++) {
            memcpy(row + (size_t)i * 4, color, 4);
            visited[(size_t)seed.y * width + i] = 1;
        }

        if (left < minX) minX = left;
        if (right > maxX) maxX = right;
        if (seed.y < minY) minY = seed.y;
        if (seed.y > maxY) maxY = seed.y;

        // One seed per matching run in the rows above and below
        for (int ny = seed.y - 1; ny <= seed.y + 1 && ok; ny += 2) {
            if (ny < 0 || ny >= height)
                continue;
            int inRun = 0;
            for (int i = left; i <= right; i++) {
                if (MATCHES(i, ny)) {
                    if (!inRun && !SWJNPush(&stack, i, ny)) {
                        ok = 0;
                        break;
                    }
                    inRun = 1;
                } else {
                    inRun = 0;
                }
            }
        }
    }

    #undef MATCHES

    free(stack.items);
    free(visited);

    *outX = minX;
    *outY = minY;
    *outW = maxX - minX + 1;
    *outH = maxY - minY + 1;
    return 1;
}
