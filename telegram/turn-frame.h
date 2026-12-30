/* Turn a camera frame as its rotation tag asks, for programs that do not know the tag */
/* SPDX-License-Identifier: MIT */
#pragma once

#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

/* Where the pixels of one output column or row come from, as byte offsets in the source */
struct turn_step {
	uint32_t a, b;		/* the two nearest source pixels */
	uint32_t part;		/* share of b, 0 to 256 */
};

static void turn_steps(struct turn_step *s, uint32_t n_out, uint32_t n_in, uint32_t bytes, bool reverse)
{
	for (uint32_t i = 0; i < n_out; i++) {
		/* middle of the output pixel in the source, in 1/256 pixels */
		int64_t pos = ((2 * (int64_t)i + 1) * n_in * 128) / n_out - 128;
		if (pos < 0)
			pos = 0;
		uint32_t a = pos >> 8, b = a + 1 < n_in ? a + 1 : a;
		s[i].part = pos & 255;
		s[i].a = (reverse ? n_in - 1 - a : a) * bytes;
		s[i].b = (reverse ? n_in - 1 - b : b) * bytes;
	}
}

/*
 * One plane. The picture goes to the rectangle x0, y0, w, h of the output and is scaled if its size differs.
 * tag: enum spa_meta_videotransform_value, 0 to 3 are clockwise steps of 90 degrees, 4 to 7 the same after mirroring.
 * px: bytes per pixel, 1, or 2 for interleaved colour. steps: room for w + h entries.
 */
static void turn_plane(uint8_t *dst, uint32_t dst_stride, uint32_t x0, uint32_t y0, uint32_t w, uint32_t h,
		const uint8_t *src, uint32_t src_stride, uint32_t src_w, uint32_t src_h,
		uint32_t tag, uint32_t px, struct turn_step *steps)
{
	const uint32_t r = tag & 3, tile = 32;
	const bool mirror = tag & 4, odd = r & 1;
	const bool scaled = odd ? (w != src_h || h != src_w) : (w != src_w || h != src_h);
	struct turn_step *sx = steps, *sy = steps + w;

	dst += (size_t)y0 * dst_stride + (size_t)x0 * px;

	if (tag == 0 && !scaled) {
		for (uint32_t y = 0; y < h; y++)
			memcpy(dst + (size_t)y * dst_stride, src + (size_t)y * src_stride, (size_t)w * px);
		return;
	}
	if (odd) {
		turn_steps(sx, w, src_h, src_stride, r == 1);
		turn_steps(sy, h, src_w, px, (r == 3) != mirror);
	} else {
		turn_steps(sx, w, src_w, px, (r == 2) != mirror);
		turn_steps(sy, h, src_h, src_stride, r == 2);
	}
	/* In tiles, because a turned picture jumps to another source line with every pixel */
	for (uint32_t ty = 0; ty < h; ty += tile) {
		const uint32_t y_end = ty + tile < h ? ty + tile : h;
		for (uint32_t tx = 0; tx < w; tx += tile) {
			const uint32_t x_end = tx + tile < w ? tx + tile : w;
			for (uint32_t y = ty; y < y_end; y++) {
				uint8_t *d = dst + (size_t)y * dst_stride;
				const uint8_t *s = src + sy[y].a, *t = src + sy[y].b;
				const uint32_t v = sy[y].part;

				if (!scaled && px == 1) {
					for (uint32_t x = tx; x < x_end; x++)
						d[x] = s[sx[x].a];
				} else if (!scaled) {
					for (uint32_t x = tx; x < x_end; x++) {
						d[2 * x] = s[sx[x].a];
						d[2 * x + 1] = s[sx[x].a + 1];
					}
				} else {
					for (uint32_t x = tx; x < x_end; x++) {
						const uint32_t a = sx[x].a, b = sx[x].b, u = sx[x].part;
						for (uint32_t c = 0; c < px; c++) {
							uint32_t top = s[a + c] * (256 - u) + s[b + c] * u;
							uint32_t low = t[a + c] * (256 - u) + t[b + c] * u;
							d[px * x + c] = (top * (256 - v) + low * v + 32768) >> 16;
						}
					}
				}
			}
		}
	}
}

/* Size in bytes of a frame with 4:2:0 colour and no padding. Width and height have to be even. */
static inline size_t turn_frame_size(uint32_t w, uint32_t h)
{
	return (size_t)w * h * 3 / 2;
}

/*
 * A whole 4:2:0 frame: three planes (I420, YV12), or two with interleaved colour (NV12, NV21).
 * If the turned picture has another shape than the output, it is fitted in and the rest is black.
 */
static bool turn_frame(uint8_t *dst, uint32_t dst_w, uint32_t dst_h,
		const uint8_t *src, uint32_t src_stride, uint32_t src_w, uint32_t src_h,
		uint32_t tag, bool interleaved)
{
	const uint32_t w = tag & 1 ? src_h : src_w, h = tag & 1 ? src_w : src_h;
	uint32_t fit_w = dst_w, fit_h = dst_h, x0, y0;
	struct turn_step *steps = malloc(((size_t)dst_w + dst_h) * sizeof(*steps));

	if (steps == NULL)
		return false;

	if ((uint64_t)w * dst_h > (uint64_t)h * dst_w)
		fit_h = ((uint64_t)h * dst_w / w) & ~1u;
	else
		fit_w = ((uint64_t)w * dst_h / h) & ~1u;
	x0 = ((dst_w - fit_w) / 2) & ~1u;
	y0 = ((dst_h - fit_h) / 2) & ~1u;

	if (fit_w != dst_w || fit_h != dst_h) {
		memset(dst, 16, (size_t)dst_w * dst_h);
		memset(dst + (size_t)dst_w * dst_h, 128, (size_t)dst_w * dst_h / 2);
	}
	turn_plane(dst, dst_w, x0, y0, fit_w, fit_h, src, src_stride, src_w, src_h, tag, 1, steps);

	dst += (size_t)dst_w * dst_h;
	src += (size_t)src_stride * src_h;
	if (interleaved) {
		turn_plane(dst, dst_w, x0 / 2, y0 / 2, fit_w / 2, fit_h / 2,
				src, src_stride, src_w / 2, src_h / 2, tag, 2, steps);
	} else {
		for (int i = 0; i < 2; i++) {
			turn_plane(dst, dst_w / 2, x0 / 2, y0 / 2, fit_w / 2, fit_h / 2,
					src, src_stride / 2, src_w / 2, src_h / 2, tag, 1, steps);
			dst += (size_t)dst_w * dst_h / 4;
			src += (size_t)src_stride * src_h / 4;
		}
	}
	free(steps);
	return true;
}
