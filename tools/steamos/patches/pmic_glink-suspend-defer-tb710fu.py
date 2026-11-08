#!/usr/bin/env python3
"""TB710FU: pmic_glink suspend-deferral patch.

Defer PMIC glink client notifications while the system is suspended so client
workers never touch buses/devices that are already off (fixes the hard reset
when a PD charger is plugged in during s2idle suspend).

The wakeup is optional: by default the system stays asleep and the queued
messages are delivered on resume ("silent charging"); boot with
`pmic_glink.tb_defer_wake=1` to wake immediately instead.

Apply in the kernel tree, then rebuild Image:
    python3 pmic_glink-suspend-defer-tb710fu.py
    make -s LOCALVERSION= Image -j"$(nproc)"
"""
import re

p = "drivers/soc/qcom/pmic_glink.c"
s = open(p).read()
if "pmic_glink_deferred" in s:
    print("already patched")
    raise SystemExit

# 1) state fields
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

# 2) module parameter for the optional wakeup
old = "static struct pmic_glink *__pmic_glink;"
assert old in s, "global anchor"
s = s.replace(
    old,
    "/* TB710FU: 0 = stay asleep when a notification is deferred (silent\n"
    " * charging), 1 = wake the system to process it immediately. */\n"
    "static bool tb_defer_wake;\n"
    "module_param_named(tb_defer_wake, tb_defer_wake, bool, 0644);\n\n" + old,
    1,
)

# 3) replace the rpmsg callback with dispatch + deferral + PM hooks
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
		if (tb_defer_wake)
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

# 4) probe init
old = "\tdev_set_drvdata(&pdev->dev, pg);"
assert old in s, "probe anchor"
s = s.replace(
    old,
    old + "\n\n\tdevice_init_wakeup(&pdev->dev, true);\n"
    "\tspin_lock_init(&pg->defer_lock);\n\tINIT_LIST_HEAD(&pg->deferred);",
    1,
)

# 5) register PM ops
old = "\t\t.of_match_table = pmic_glink_of_match,\n\t},"
assert old in s, "driver anchor"
s = s.replace(
    old,
    "\t\t.of_match_table = pmic_glink_of_match,\n\t\t.pm = &pmic_glink_pm_ops,\n\t},",
    1,
)

open(p, "w").write(s)
print("pmic_glink suspend-deferral patched (silent by default)")
