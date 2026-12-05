// SPDX-License-Identifier: GPL-2.0
/*
 * rmx3081_battery_status: RMX3081 battery status shim for mainline Linux.
 *
 * Concept and status/scope architecture credit:
 *   asidko/pm6150-charger-mainline, kernel/joyeuse_battery_shim (GPL-2.0)
 *
 * This is an RMX3081-specific implementation. It intentionally contains
 * no battery OCV table, capacity smoothing, or monotonicity filtering:
 * voltage, capacity, temperature, and charge-full values are forwarded
 * directly from qcom_qg. Only CURRENT_NOW/CURRENT_AVG are sign-normalized
 * to the kernel power_supply convention (positive = current into the
 * battery), because Qualcomm's raw convention is the opposite.
 *
 * STATUS is derived from the TCPM source power supply's ONLINE property
 * and actual battery current, with hysteresis so UPower does not flap
 * around the charging/discharging threshold.
 */

#include <linux/module.h>
#include <linux/power_supply.h>
#include <linux/notifier.h>
#include <linux/mutex.h>
#include <linux/string.h>
#include <linux/err.h>
#include <linux/workqueue.h>
#include <linux/jiffies.h>
#include <linux/fs.h>

#define QG_NAME                 "qcom_qg"
#define DEFAULT_TCPM_PSY_NAME   "tcpm-source-psy-c440000.spmi:pmic@0:typec@1500"
#define TYPEC_ROLE_FILE         "/sys/class/typec/port0/power_role"
#define CHG_ENTER_UA            100000
#define CHG_EXIT_UA             50000
#define DISCHG_ENTER_UA         (-100000)
#define DISCHG_EXIT_UA          (-50000)
#define FULL_CAPACITY           98
#define REFRESH_MS              3000

static int qg_current_sign = -1;
module_param(qg_current_sign, int, 0644);
MODULE_PARM_DESC(qg_current_sign,
	"Multiplier from qcom_qg CURRENT_NOW to kernel convention "
	"(positive=charging). Default -1 for Qualcomm raw convention.");

static char *tcpm_psy_name = DEFAULT_TCPM_PSY_NAME;
module_param(tcpm_psy_name, charp, 0644);
MODULE_PARM_DESC(tcpm_psy_name,
	"TCPM source power_supply name used for ONLINE/input detection.");

static int sim_online = -1;
module_param(sim_online, int, 0644);
MODULE_PARM_DESC(sim_online,
	"Test override for Type-C input presence: -1=auto (default), 0=offline, 1=online.");

static int sim_current_ua = INT_MIN;
module_param(sim_current_ua, int, 0644);
MODULE_PARM_DESC(sim_current_ua,
	"Test override for normalized battery current in uA; INT_MIN=auto (default).");

static struct power_supply *shim_psy;
static bool shim_published;
static DEFINE_MUTEX(publish_lock);
static DEFINE_MUTEX(status_lock);
static int last_status = POWER_SUPPLY_STATUS_UNKNOWN;

static int read_prop(const char *name, enum power_supply_property prop,
		     union power_supply_propval *val)
{
	struct power_supply *src;
	int rc;

	src = power_supply_get_by_name(name);
	if (!src)
		return -ENODEV;
	rc = power_supply_get_property(src, prop, val);
	power_supply_put(src);
	return rc;
}

static bool typec_port_is_sink(void)
{
	struct file *f;
	char buf[64];
	loff_t pos = 0;
	ssize_t n;

	f = filp_open(TYPEC_ROLE_FILE, O_RDONLY, 0);
	if (IS_ERR(f))
		return false;
	n = kernel_read(f, buf, sizeof(buf) - 1, &pos);
	filp_close(f, NULL);
	if (n <= 0)
		return false;
	buf[n] = '\0';
	return strstr(buf, "[sink]") != NULL;
}

static bool input_online(void)
{
	union power_supply_propval val = {0};
	int rc;

	if (sim_online >= 0)
		return sim_online != 0;

	rc = read_prop(tcpm_psy_name, POWER_SUPPLY_PROP_ONLINE, &val);
	if (!rc)
		return val.intval != 0;

	return typec_port_is_sink();
}

static int normalized_current_ua(int *out)
{
	union power_supply_propval val = {0};
	int sign = qg_current_sign;
	int rc;

	if (sim_current_ua != INT_MIN) {
		*out = sim_current_ua;
		return 0;
	}

	rc = read_prop(QG_NAME, POWER_SUPPLY_PROP_CURRENT_NOW, &val);
	if (rc)
		return rc;
	if (!sign)
		sign = 1;
	*out = val.intval * sign;
	return 0;
}

static int classify_status(int ua, int capacity, bool online)
{
	int prev = last_status;
	int next;

	if (online) {
		if (prev == POWER_SUPPLY_STATUS_CHARGING &&
		    ua > CHG_EXIT_UA)
			next = POWER_SUPPLY_STATUS_CHARGING;
		else if (ua > CHG_ENTER_UA)
			next = POWER_SUPPLY_STATUS_CHARGING;
		else if (prev == POWER_SUPPLY_STATUS_DISCHARGING &&
			 ua < DISCHG_EXIT_UA)
			next = POWER_SUPPLY_STATUS_DISCHARGING;
		else if (ua < DISCHG_ENTER_UA)
			next = POWER_SUPPLY_STATUS_DISCHARGING;
		else if (capacity >= FULL_CAPACITY &&
			 abs(ua) <= CHG_ENTER_UA)
			next = POWER_SUPPLY_STATUS_FULL;
		else
			next = POWER_SUPPLY_STATUS_NOT_CHARGING;
	} else {
		if (prev == POWER_SUPPLY_STATUS_DISCHARGING &&
		    ua < DISCHG_EXIT_UA)
			next = POWER_SUPPLY_STATUS_DISCHARGING;
		else if (ua < DISCHG_ENTER_UA)
			next = POWER_SUPPLY_STATUS_DISCHARGING;
		else if (capacity >= FULL_CAPACITY &&
			 abs(ua) <= CHG_ENTER_UA)
			next = POWER_SUPPLY_STATUS_FULL;
		else
			next = POWER_SUPPLY_STATUS_NOT_CHARGING;
	}

	last_status = next;
	return next;
}

static int shim_get_property(struct power_supply *psy,
			     enum power_supply_property prop,
			     union power_supply_propval *val)
{
	int rc;

	switch (prop) {
	case POWER_SUPPLY_PROP_STATUS: {
		union power_supply_propval cap = {0};
		bool online;
		int ua;

		rc = normalized_current_ua(&ua);
		if (rc)
			return rc;
		rc = read_prop(QG_NAME, POWER_SUPPLY_PROP_CAPACITY, &cap);
		if (rc)
			return rc;
		online = input_online();
		mutex_lock(&status_lock);
		val->intval = classify_status(ua, cap.intval, online);
		mutex_unlock(&status_lock);
		return 0;
	}
	case POWER_SUPPLY_PROP_SCOPE:
		val->intval = POWER_SUPPLY_SCOPE_SYSTEM;
		return 0;
	case POWER_SUPPLY_PROP_PRESENT:
		val->intval = 1;
		return 0;
	case POWER_SUPPLY_PROP_MODEL_NAME:
		val->strval = "RMX3081-4500";
		return 0;
	case POWER_SUPPLY_PROP_MANUFACTURER:
		val->strval = "Realme";
		return 0;
	case POWER_SUPPLY_PROP_CURRENT_NOW:
	case POWER_SUPPLY_PROP_CURRENT_AVG:
		rc = read_prop(QG_NAME, prop, val);
		if (!rc && qg_current_sign)
			val->intval *= qg_current_sign;
		return rc;
	default:
		return read_prop(QG_NAME, prop, val);
	}
}

static enum power_supply_property shim_props[] = {
	POWER_SUPPLY_PROP_STATUS,
	POWER_SUPPLY_PROP_SCOPE,
	POWER_SUPPLY_PROP_PRESENT,
	POWER_SUPPLY_PROP_TECHNOLOGY,
	POWER_SUPPLY_PROP_CAPACITY,
	POWER_SUPPLY_PROP_VOLTAGE_NOW,
	POWER_SUPPLY_PROP_VOLTAGE_AVG,
	POWER_SUPPLY_PROP_VOLTAGE_OCV,
	POWER_SUPPLY_PROP_VOLTAGE_MIN_DESIGN,
	POWER_SUPPLY_PROP_VOLTAGE_MAX_DESIGN,
	POWER_SUPPLY_PROP_CURRENT_NOW,
	POWER_SUPPLY_PROP_CURRENT_AVG,
	POWER_SUPPLY_PROP_CHARGE_FULL,
	POWER_SUPPLY_PROP_CHARGE_FULL_DESIGN,
	POWER_SUPPLY_PROP_TEMP,
	POWER_SUPPLY_PROP_MODEL_NAME,
	POWER_SUPPLY_PROP_MANUFACTURER,
};

static const struct power_supply_desc shim_desc = {
	.name		= "rmx3081_battery",
	.type		= POWER_SUPPLY_TYPE_BATTERY,
	.properties	= shim_props,
	.num_properties	= ARRAY_SIZE(shim_props),
	.get_property	= shim_get_property,
};

static int try_publish(void)
{
	struct power_supply_config cfg = {0};
	struct power_supply *qg;
	int rc = 0;

	mutex_lock(&publish_lock);
	if (shim_published)
		goto out;

	qg = power_supply_get_by_name(QG_NAME);
	if (!qg) {
		rc = -EAGAIN;
		goto out;
	}
	power_supply_put(qg);

	shim_psy = power_supply_register(NULL, &shim_desc, &cfg);
	if (IS_ERR(shim_psy)) {
		rc = PTR_ERR(shim_psy);
		shim_psy = NULL;
		pr_err("rmx3081_battery_status: register failed (%d)\n", rc);
		goto out;
	}
	shim_published = true;
	pr_info("rmx3081_battery_status: registered /sys/class/power_supply/rmx3081_battery\n");
out:
	mutex_unlock(&publish_lock);
	return rc;
}

static int shim_notify(struct notifier_block *nb, unsigned long ev, void *v)
{
	struct power_supply *src = v;

	if (!src || !src->desc || !src->desc->name)
		return NOTIFY_OK;
	if (src == shim_psy)
		return NOTIFY_OK;
	if (ev != PSY_EVENT_PROP_CHANGED)
		return NOTIFY_OK;

	if (!shim_published && !strcmp(src->desc->name, QG_NAME)) {
		try_publish();
		return NOTIFY_OK;
	}

	if (shim_published &&
	    (!strcmp(src->desc->name, QG_NAME) ||
	     !strncmp(src->desc->name, "tcpm-source-psy-",
		      sizeof("tcpm-source-psy-") - 1)))
		power_supply_changed(shim_psy);
	return NOTIFY_OK;
}

static struct notifier_block shim_nb = {
	.notifier_call = shim_notify,
};

static struct delayed_work refresh_work;

static void refresh_fn(struct work_struct *work)
{
	if (shim_published)
		power_supply_changed(shim_psy);
	schedule_delayed_work(&refresh_work, msecs_to_jiffies(REFRESH_MS));
}

static int __init rmx3081_battery_status_init(void)
{
	int rc;

	rc = power_supply_reg_notifier(&shim_nb);
	if (rc)
		return rc;

	INIT_DELAYED_WORK(&refresh_work, refresh_fn);
	try_publish();
	schedule_delayed_work(&refresh_work, msecs_to_jiffies(REFRESH_MS));
	return 0;
}

static void __exit rmx3081_battery_status_exit(void)
{
	cancel_delayed_work_sync(&refresh_work);
	power_supply_unreg_notifier(&shim_nb);
	if (shim_psy)
		power_supply_unregister(shim_psy);
}

module_init(rmx3081_battery_status_init);
module_exit(rmx3081_battery_status_exit);

MODULE_LICENSE("GPL v2");
MODULE_AUTHOR("RMX3081 mainline contributors; upstream concept by asidko");
MODULE_DESCRIPTION("RMX3081 battery status shim for qcom_qg and TCPM");
MODULE_VERSION("1.0");
MODULE_SOFTDEP("pre: qcom_qg tcpm");