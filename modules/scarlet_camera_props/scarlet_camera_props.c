// SPDX-License-Identifier: GPL-2.0
/*
 * Describe camera location and rotation on google,scarlet tablets.
 *
 * Stock device trees do not say which camera is which, or that the rear one is
 * mounted upside down. This adds those properties at load time, before the
 * sensor drivers read them, for kernels without
 * "arm64: dts: rockchip: scarlet: Describe camera location and rotation".
 * It does nothing when the device tree already has them.
 */
#include <linux/module.h>
#include <linux/of.h>

#define PROP_U32(_name, _val) {					\
	.name = _name,						\
	.length = sizeof(__be32),				\
	.value = &(__be32){ cpu_to_be32(_val) },		\
}

/* orientation: 0 = front, 1 = back. rotation: degrees, relative to landscape */
static struct property rear_props[] = {
	PROP_U32("orientation", 1), PROP_U32("rotation", 180),
};

static struct property front_props[] = {
	PROP_U32("orientation", 0), PROP_U32("rotation", 0),
};

static void __init add_props(const char *compatible, struct property *props, int n)
{
	struct device_node *np = of_find_compatible_node(NULL, NULL, compatible);
	int i, ret;

	if (!np)
		return;

	for (i = 0; i < n; i++) {
		if (of_property_present(np, props[i].name))
			continue;
		ret = of_add_property(np, &props[i]);
		if (ret)
			pr_warn("%pOF: cannot add %s: %d\n", np, props[i].name, ret);
	}
	of_node_put(np);
}

static int __init scarlet_camera_props_init(void)
{
	if (!of_machine_is_compatible("google,scarlet"))
		return -ENODEV;

	add_props("ovti,ov5695", rear_props, ARRAY_SIZE(rear_props));
	add_props("ovti,ov2685", front_props, ARRAY_SIZE(front_props));
	return 0;
}
module_init(scarlet_camera_props_init);
/* No module_exit: the device tree keeps pointing at the properties above */

MODULE_DESCRIPTION("Camera location and rotation for google,scarlet tablets");
MODULE_LICENSE("GPL");
