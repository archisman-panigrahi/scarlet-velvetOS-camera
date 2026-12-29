/* Let the rotation tag of camera frames follow the way the device is held */
/* SPDX-License-Identifier: MIT */
#pragma once

#include <climits>
#include <cstdint>
#include <cstdio>
#include <cstdlib>

#include <fcntl.h>
#include <unistd.h>

#include <spa/buffer/meta.h>

#include <libcamera/camera.h>
#include <libcamera/orientation.h>
#include <libcamera/property_ids.h>
#include <libcamera/version.h>

#if LIBCAMERA_VERSION_MAJOR == 0 && LIBCAMERA_VERSION_MINOR < 8
#define FRONT_CAMERA libcamera::properties::CameraLocationFront
#else
#define FRONT_CAMERA libcamera::properties::LocationFront
#endif

/*
 * How far the device is turned clockwise away from the position in which the
 * cameras are upright: 0, 90, 180 or 270. A program that reads the orientation
 * sensor writes it to $XDG_RUNTIME_DIR/camera-device-rotation.
 */
static inline uint32_t read_device_rotation()
{
	const char *dir = getenv("XDG_RUNTIME_DIR");
	char path[PATH_MAX], text[8] = {};

	if (dir == nullptr ||
	    snprintf(path, sizeof(path), "%s/camera-device-rotation", dir) >= (int)sizeof(path))
		return 0;

	int fd = open(path, O_RDONLY | O_CLOEXEC | O_NONBLOCK);
	if (fd < 0)
		return 0;
	ssize_t len = read(fd, text, sizeof(text) - 1);
	close(fd);
	if (len <= 0)
		return 0;

	int value = atoi(text);
	return value == 90 || value == 180 || value == 270 ? value : 0;
}

/*
 * Set the rotation tag for the next frame: how libcamera delivers the picture
 * plus how the device is held. The tag values 0 to 3 are steps of 90 degrees.
 */
static inline void follow_device_rotation(struct spa_meta_videotransform *tag,
		libcamera::Orientation orientation, const libcamera::Camera &camera)
{
	uint32_t steps, rotation;

	if (tag == nullptr)
		return;

	switch (orientation) {
	case libcamera::Orientation::Rotate0:
		steps = SPA_META_TRANSFORMATION_None;
		break;
	case libcamera::Orientation::Rotate90:
		steps = SPA_META_TRANSFORMATION_270;
		break;
	case libcamera::Orientation::Rotate180:
		steps = SPA_META_TRANSFORMATION_180;
		break;
	case libcamera::Orientation::Rotate270:
		steps = SPA_META_TRANSFORMATION_90;
		break;
	default:
		return;		/* mirrored: keep the tag that PipeWire has set */
	}

	/* A camera that faces the user turns the other way */
	rotation = read_device_rotation();
	auto location = camera.properties().get(libcamera::properties::Location);
	if (rotation != 0 && location && *location == FRONT_CAMERA)
		rotation = 360 - rotation;

	tag->transform = (steps + rotation / 90) % 4;
}
