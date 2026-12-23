/*
 * PS2 EE MMI 32-bit scaled bilinear OVER.
 *
 * Keep Pixman's exact bilinear weight extraction and fixed-point
 * transform. Taps and weights are gathered for up to 16 pixels, then
 * interpolated and composited by R5900 128-bit MMI kernels, bit for bit
 * equal to bilinear_interpolation(). Taps that may leave the source use
 * Pixman's repeat() helper; interior batches skip it.
 *
 * Permission is hereby granted, free of charge, to any person obtaining
 * a copy of this software and associated documentation files (the
 * "Software"), to deal in the Software without restriction, including
 * without limitation the rights to use, copy, modify, merge, publish,
 * distribute, sublicense, and/or sell copies of the Software, and to
 * permit persons to whom the Software is furnished to do so, subject
 * to the following conditions: the above copyright notice and this
 * permission notice shall be included in all copies or substantial
 * portions of the Software.
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
 * EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES
 * OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
 * NONINFRINGEMENT.
 */
#ifdef HAVE_CONFIG_H
#include <pixman-config.h>
#endif

#include <stdint.h>
#include "pixman-private.h"
#include "pixman-inlines.h"
#include "pixman-combine32.h"

extern void ee_mmi_over_quads (uint32_t *dst, const uint32_t *src,
                               unsigned int quads, const uint16_t *constants);

/* Blocks of 128 bytes: tl, tr, bl, br, then their weights. */
extern void ee_mmi_bilinear_quads (uint32_t *dst, const uint32_t *gathered,
                                   unsigned int blocks,
                                   const uint16_t *constants);

static const uint16_t bilinear_constants[16] __attribute__((aligned(16))) =
{
    255, 255, 255, 255, 255, 255, 255, 255,
    128, 128, 128, 128, 128, 128, 128, 128
};

/* The same scalar premultiplied OVER calculation as Pixman's fast path. */
static force_inline void
bilinear_over_pixel (uint32_t *dst, uint32_t s)
{
    if (s)
    {
        uint32_t a = 255 - (s >> 24);
        if (a == 0)
            *dst = s;
        else
            UN8x4_MUL_UN8_ADD_UN8x4 (*dst, a, s);
    }
}

static force_inline uint32_t
bilinear_row_pixel (const uint32_t *row, int x, int w,
                    pixman_repeat_t mode, uint32_t opaque)
{
    if (!row || !repeat (mode, &x, w))
        return 0;
    return row[x] | opaque;
}

static uint32_t
bilinear_fetch (const uint32_t *top, const uint32_t *bottom, int w,
                pixman_repeat_t mode, pixman_fixed_t vx, int dy,
                uint32_t opaque)
{
    int x = pixman_fixed_to_int (vx);
    int dx = pixman_fixed_to_bilinear_weight (vx);
    int x2 = dx ? x + 1 : x;
    uint32_t tl = bilinear_row_pixel (top, x, w, mode, opaque);
    uint32_t tr = bilinear_row_pixel (top, x2, w, mode, opaque);
    uint32_t bl = bilinear_row_pixel (bottom, x, w, mode, opaque);
    uint32_t br = bilinear_row_pixel (bottom, x2, w, mode, opaque);

    return bilinear_interpolation (tl, tr, bl, br, dx, dy);
}

/* The four 14-bit weights of a pixel sum to 16384, so (sum >> 14) is the
 * same integer as Pixman's (sum of 8.8 x 8.8 weights) >> 16. */
static force_inline void
bilinear_put_weights (uint32_t *g, int dx, uint32_t wy0, uint32_t wy1)
{
    uint32_t r0 = wy0 * (uint32_t)dx, r1 = wy1 * (uint32_t)dx;

    g[16] = (wy0 << 7) - r0;
    g[20] = r0;
    g[24] = (wy1 << 7) - r1;
    g[28] = r1;
}

void
ee_mmi_composite_bilinear_over_8888 (pixman_implementation_t *imp,
                                     pixman_composite_info_t *info)
{
    PIXMAN_COMPOSITE_ARGS (info);
    enum { BATCH = 16 };
    uint32_t gather[BATCH * 8] __attribute__((aligned(16)));
    uint32_t staged[BATCH] __attribute__((aligned(16)));
    uint32_t *src_base, *dst_line;
    int src_stride, dst_stride, sw, sh;
    pixman_vector_t v;
    pixman_fixed_t unit_x, unit_y, vy;
    pixman_repeat_t mode;
    pixman_bool_t alias;
    uint32_t opaque;

    PIXMAN_IMAGE_GET_LINE (src_image, 0, 0, uint32_t, src_stride, src_base, 1);
    PIXMAN_IMAGE_GET_LINE (dest_image, dest_x, dest_y, uint32_t,
                           dst_stride, dst_line, 1);
    v.vector[0] = pixman_int_to_fixed (src_x) + pixman_fixed_1 / 2;
    v.vector[1] = pixman_int_to_fixed (src_y) + pixman_fixed_1 / 2;
    v.vector[2] = pixman_fixed_1;
    if (!pixman_transform_point_3d (src_image->common.transform, &v))
        return;
    unit_x = src_image->common.transform->matrix[0][0];
    unit_y = src_image->common.transform->matrix[1][1];
    v.vector[0] -= pixman_fixed_1 / 2;
    v.vector[1] -= pixman_fixed_1 / 2;
    sw = src_image->bits.width;
    sh = src_image->bits.height;
    mode = src_image->common.repeat;
    opaque = (src_image->bits.format == PIXMAN_x8r8g8b8 ||
              src_image->bits.format == PIXMAN_x8b8g8r8) ? 0xff000000u : 0;
    alias = (src_image->bits.bits == dest_image->bits.bits);
    if (sw <= 0 || sh <= 0)
        return;

    for (vy = v.vector[1]; height-- > 0; vy += unit_y, dst_line += dst_stride)
    {
        uint32_t *dst = dst_line;
        size_t n = (size_t)width;
        pixman_fixed_t vx = v.vector[0];
        int dy = pixman_fixed_to_bilinear_weight (vy);
        int ty = pixman_fixed_to_int (vy), by = dy ? ty + 1 : ty;
        const uint32_t *top, *bottom;

        top = repeat (mode, &ty, sh) ?
              src_base + (ptrdiff_t)ty * src_stride : NULL;
        bottom = repeat (mode, &by, sh) ?
                 src_base + (ptrdiff_t)by * src_stride : NULL;

        if (n >= 8 && !alias)
        {
            uint32_t wy0 = (uint32_t)(128 - dy) * 0x10001u;
            uint32_t wy1 = (uint32_t)dy * 0x10001u;

            for (; (uintptr_t)dst & 15; --n, vx += unit_x)
                bilinear_over_pixel (dst++, bilinear_fetch (top, bottom, sw,
                                                            mode, vx, dy,
                                                            opaque));
            while (n >= 4)
            {
                size_t count = n >= BATCH ? BATCH : (n & ~(size_t)3), i;
                int64_t end = (int64_t)vx + (int64_t)unit_x * (int)(count - 1);
                int64_t lo = vx < end ? vx : end, hi = vx < end ? end : vx;
                uint32_t *g = gather;

                /* Both taps of every pixel are inside the row: no repeat().
                 * x+1 is read even if its weight is zero. */
                if (top && bottom && lo >= 0 &&
                    hi < (int64_t)(sw - 1) * pixman_fixed_1)
                {
                    for (i = 0; i < count; ++i)
                    {
                        const uint32_t *t = top + pixman_fixed_to_int (vx);
                        const uint32_t *b = bottom + pixman_fixed_to_int (vx);
                        int dx = pixman_fixed_to_bilinear_weight (vx);

                        g[0] = t[0] | opaque;
                        g[4] = t[1] | opaque;
                        g[8] = b[0] | opaque;
                        g[12] = b[1] | opaque;
                        bilinear_put_weights (g, dx, wy0, wy1);
                        vx += unit_x;
                        g += (i & 3) == 3 ? 29 : 1;
                    }
                }
                else
                {
                    for (i = 0; i < count; ++i)
                    {
                        int x = pixman_fixed_to_int (vx);
                        int dx = pixman_fixed_to_bilinear_weight (vx);
                        int x2 = dx ? x + 1 : x;

                        g[0] = bilinear_row_pixel (top, x, sw, mode, opaque);
                        g[4] = bilinear_row_pixel (top, x2, sw, mode, opaque);
                        g[8] = bilinear_row_pixel (bottom, x, sw, mode, opaque);
                        g[12] = bilinear_row_pixel (bottom, x2, sw, mode,
                                                    opaque);
                        bilinear_put_weights (g, dx, wy0, wy1);
                        vx += unit_x;
                        g += (i & 3) == 3 ? 29 : 1;
                    }
                }
                ee_mmi_bilinear_quads (staged, gather, (unsigned)(count / 4),
                                       bilinear_constants);
                ee_mmi_over_quads (dst, staged, (unsigned)(count / 4),
                                   bilinear_constants);
                dst += count;
                n -= count;
            }
        }
        for (; n--; vx += unit_x)
            bilinear_over_pixel (dst++, bilinear_fetch (top, bottom, sw, mode,
                                                        vx, dy, opaque));
    }
}
