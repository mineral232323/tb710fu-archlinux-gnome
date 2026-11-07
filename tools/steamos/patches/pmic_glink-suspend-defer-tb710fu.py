#!/usr/bin/env python3
"""Apply the TB710FU pmic_glink suspend-deferral patch in the kernel tree."""
import re

p = "drivers/soc/qcom/pmic_glink.c"
s = open(p).read()
if "pmic_glink_deferred" in s:
    print("already patched")
    raise SystemExit

old = "\t/* serializing clients list updates */\n\tspinlock_t client_lock;\n\tstruct list_head clients;\n};"
assert old in s, "struct anchor"
new = (
    "\t/* serializing clients list updates */\n"
    "\tspinlock_t client_lock;\n"
    "\tstruct list_head clients;\n\n"
    "\t/* TB710FU: defer PMIC glink notifications while suspended so client\n"
    "\t * workers never touch buses/devices that are already off. */\n"
    "\tbool suspended;\n"
    "\tspinlock_t defer_lock;\n"
    "\tstruct list_head deferred;\n"
    "};\n\n"
    "struct pmic_glink_deferred {\n"
    "\tstruct list_head node;\n"
    "\tu32 owner;\n"
    "\tu32 len;\n"
    "\tu8 data[];\n"
    "};"
)
s = s.replace(old, new, 1)

pat = re.compile(
    r"static int pmic_glink_rpmsg_callback\(struct rpmsg_device \*rpdev, void \*data,\n.*?\n\}\n",
    re.S,
)
m = pat.search(s)
assert m, "callback regex"

newcb = r'''static void pmic_glink_dispatch(struct pmic_glink *pg, void *data, int len)
{
	struct pmic_glink_client *client;
	struct pmic_glink_hdr *hdr = data;
	unsigned long flags;

	spin_lock_irqsave(&pg->client_lock, flags);
	list_for_each_entry(client, &pg->clients, node) {
		if (client->id == le32_to_cpu(hdr->owner))
			client->cb(data, len, client->priv);
	}
	spin_unlock_irqrestore(&pg->client_lock, flags);
}

static int pmic_glink_rpmsg_callback(struct rpmsg_device *rpdev, void *data,
				     int len, void *priv, u32 addr)
{
	struct pmic_glink_hdr *hdr = data;
	struct pmic_glink *pg = dev_get_drvdata(&rpdev->dev);
	unsigned long flags;

	if (len < sizeof(*hdr)) {
		dev_warn(pg->dev, "ignoring truncated message\n");
		return 0;
	}

	if (pg->suspended) {
		struct pmic_glink_deferred *msg;

		msg = kmalloc(sizeof(*msg) + len, GFP_ATOMIC);
		if (msg) {
			msg->owner = le32_to_cpu(hdr->owner);
			msg->len = len;
			memcpy(msg->data, data, len);
			spin_lock_irqsave(&pg->defer_lock, flags);
			list_add_tail(&msg->node, &pg->deferred);
			spin_unlock_irqrestore(&pg->defer_lock, flags);
		}
		/* Ask the PM core to resume so .complete() can deliver it. */
		pm_wakeup_dev_event(pg->dev, 0, true);
		return 0;
	}

	pmic_glink_dispatch(pg, data, len);

	return 0;
}

static int pmic_glink_pm_prepare(struct device *dev)
{
	struct pmic_glink *pg = dev_get_drvdata(dev);

	pg->suspended = true;

	return 0;
}

static void pmic_glink_pm_complete(struct device *dev)
{
	struct pmic_glink_deferred *msg, *tmp;
	struct pmic_glink *pg = dev_get_drvdata(dev);
	LIST_HEAD(dispatch);

	spin_lock_irq(&pg->defer_lock);
	list_splice_init(&pg->deferred, &dispatch);
	spin_unlock_irq(&pg->defer_lock);

	pg->suspended = false;

	list_for_each_entry_safe(msg, tmp, &dispatch, node) {
		list_del(&msg->node);
		pmic_glink_dispatch(pg, msg->data, msg->len);
		kfree(msg);
	}
}

static const struct dev_pm_ops pmic_glink_pm_ops = {
	.prepare = pmic_glink_pm_prepare,
	.complete = pmic_glink_pm_complete,
};
'''
s = s[: m.start()] + newcb + s[m.end():]

old_probe = "\tdev_set_drvdata(&pdev->dev, pg);"
assert old_probe in s, "probe anchor"
s = s.replace(
    old_probe,
    old_probe + "\n\n\tdevice_init_wakeup(&pdev->dev, true);\n"
    "\tspin_lock_init(&pg->defer_lock);\n\tINIT_LIST_HEAD(&pg->deferred);",
    1,
)

old_drv = "\t\t.of_match_table = pmic_glink_of_match,\n\t},"
assert old_drv in s, "driver anchor"
s = s.replace(old_drv, "\t\t.of_match_table = pmic_glink_of_match,\n\t\t.pm = &pmic_glink_pm_ops,\n\t},", 1)

open(p, "w").write(s)
print("pmic_glink patched")
