// SPDX-License-Identifier: GPL-2.0
/*
 * Copyright (c) 2026 Adine Vikash <hello@adinetech.com>
 *
 * rmx3081_battery_status: RMX3081 fuel gauge + battery status shim for mainline Linux.
 *
 * Concept and status/scope architecture credit:
 *   asidko/pm6150-charger-mainline, kernel/joyeuse_battery_shim (GPL-2.0)
 *
 * Factory battery profile source:
 *   4993881_OPPO_AA700_4500mAH_PM6250_averaged_MasterSlave_Feb2th2021
 *   (206B1 / RMX3081 qg-batterydata-4500mAH-averaged-MasterSlave.dtsi)
 *
 * Key improvements in v3.0:
 *  - Uses Realme's exact 56-point, 5-temperature (0/10/25/40/50 C) OCV-vs-SOC
 *    table (pc-temp-v1-lut) with bilinear interpolation on voltage & temp.
 *  - Scales nominal capacity by Realme's fcc1-temp-lut (4321..4543 mAh).
 *  - Cross-checks qcom_qg VOLTAGE_OCV against IR-compensated VOLTAGE_AVG and
 *    rejects stale/bogus PON OCV values (e.g. stuck 3.7028 V from pc-temp-v2)
 *    that caused the 13% -> 30% -> 80% boot jump.
 *  - Uses live-measured DC internal resistance default (185 mOhm, R^2=0.988).
 *  - Exposes runtime controls: full_uah_override, seed_capacity_pct,
 *    batt_r_int_mohm, and qg_current_sign for calibration & reboot persistence.
 */

#include <linux/module.h>
#include <linux/power_supply.h>
#include <linux/notifier.h>
#include <linux/mutex.h>
#include <linux/string.h>
#include <linux/err.h>
#include <linux/workqueue.h>
#include <linux/jiffies.h>
#include <linux/ktime.h>
#include <linux/math64.h>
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
#define DEFAULT_DESIGN_UAH      4505000LL
#define DEFAULT_TEMP_DC         250
#define REST_CURRENT_UA         250000
#define FULL_TAPER_UV           4390000
#define FULL_TAPER_UA           100000
#define EMPTY_CUTOFF_UV         3200000
#define LEARN_START_MAX_BP      2000    /* start capacity learning if <= 20.0% */
#define LEARN_MIN_FULL_UAH      2250000LL /* 50% of design floor */
#define LEARN_MAX_FULL_UAH      4730000LL /* 105% of design ceiling */
#define OCV_SEED_MAX_ERR_UV     150000
#define OCV_MAX_STEP_DENOM      50
#define OCV_DRIFT_INTERVAL_NS   (10ULL * NSEC_PER_SEC)

#define NUM_OCV_TEMPS           5
#define NUM_OCV_ROWS            56

/* Temperature columns in decidegrees C (0, 10, 25, 40, 50 C) */
static const int rmx3081_temp_cols_dc[NUM_OCV_TEMPS] = {
	0, 100, 250, 400, 500
};

/* Factory fcc1-temp-lut in mAh at 0, 10, 25, 40, 50 C (ref 25 C = 4505 mAh) */
static const int rmx3081_fcc_mah[NUM_OCV_TEMPS] = {
	4321, 4407, 4505, 4531, 4543
};

/*
 * Exact 56-point Realme factory pc-temp-v1-lut:
 *   soc_bp: basis points (0..10000, i.e. 0.00%..100.00%)
 *   v100:   voltage in 100 uV units (e.g. 44408 = 4.4408 V)
 */
struct ocv_row {
	int soc_bp;
	int v100[NUM_OCV_TEMPS];
};

static const struct ocv_row rmx3081_ocv_lut[NUM_OCV_ROWS] = {
	{ 10000, { 44237, 44337, 44408, 44425, 44432 } },
	{  9800, { 44081, 44169, 44228, 44240, 44245 } },
	{  9600, { 43870, 43985, 44048, 44060, 44064 } },
	{  9400, { 43642, 43785, 43860, 43875, 43880 } },
	{  9200, { 43419, 43574, 43663, 43680, 43689 } },
	{  9000, { 43193, 43355, 43456, 43476, 43489 } },
	{  8800, { 42962, 43127, 43233, 43260, 43276 } },
	{  8600, { 42726, 42893, 42999, 43032, 43049 } },
	{  8400, { 42489, 42653, 42762, 42798, 42816 } },
	{  8200, { 42256, 42411, 42517, 42556, 42578 } },
	{  8000, { 42025, 42172, 42273, 42311, 42338 } },
	{  7800, { 41799, 41935, 42032, 42071, 42098 } },
	{  7600, { 41577, 41704, 41793, 41834, 41858 } },
	{  7400, { 41362, 41479, 41560, 41599, 41622 } },
	{  7200, { 41154, 41260, 41333, 41369, 41390 } },
	{  7000, { 40957, 41052, 41113, 41143, 41163 } },
	{  6800, { 40760, 40850, 40900, 40925, 40944 } },
	{  6600, { 40558, 40651, 40694, 40715, 40734 } },
	{  6400, { 40356, 40462, 40497, 40514, 40532 } },
	{  6200, { 40150, 40269, 40317, 40330, 40345 } },
	{  6000, { 39937, 40046, 40122, 40140, 40156 } },
	{  5800, { 39724, 39787, 39868, 39902, 39927 } },
	{  5600, { 39514, 39555, 39592, 39632, 39661 } },
	{  5400, { 39302, 39367, 39377, 39406, 39430 } },
	{  5200, { 39138, 39204, 39207, 39225, 39245 } },
	{  5000, { 39033, 39062, 39058, 39068, 39084 } },
	{  4800, { 38949, 38937, 38926, 38930, 38942 } },
	{  4600, { 38863, 38826, 38808, 38807, 38815 } },
	{  4400, { 38776, 38725, 38698, 38693, 38698 } },
	{  4200, { 38692, 38632, 38595, 38586, 38588 } },
	{  4000, { 38616, 38549, 38502, 38487, 38486 } },
	{  3800, { 38544, 38473, 38418, 38397, 38392 } },
	{  3600, { 38480, 38404, 38342, 38314, 38305 } },
	{  3400, { 38423, 38343, 38274, 38240, 38225 } },
	{  3200, { 38371, 38288, 38214, 38175, 38155 } },
	{  3000, { 38327, 38236, 38157, 38109, 38083 } },
	{  2800, { 38289, 38193, 38102, 38037, 37996 } },
	{  2600, { 38240, 38144, 38046, 37957, 37899 } },
	{  2400, { 38155, 38066, 37970, 37869, 37799 } },
	{  2200, { 38038, 37954, 37867, 37770, 37696 } },
	{  2000, { 37910, 37830, 37750, 37659, 37584 } },
	{  1800, { 37762, 37696, 37622, 37529, 37450 } },
	{  1600, { 37595, 37545, 37478, 37383, 37303 } },
	{  1400, { 37406, 37361, 37297, 37212, 37139 } },
	{  1200, { 37306, 37210, 37152, 37082, 37014 } },
	{  1000, { 37220, 37128, 37078, 37015, 36956 } },
	{   900, { 37187, 37102, 37054, 36996, 36938 } },
	{   800, { 37156, 37083, 37035, 36985, 36924 } },
	{   700, { 37114, 37057, 37005, 36957, 36892 } },
	{   600, { 36985, 36954, 36869, 36795, 36698 } },
	{   500, { 36604, 36603, 36502, 36434, 36324 } },
	{   400, { 36097, 36118, 36016, 35951, 35838 } },
	{   300, { 35446, 35490, 35384, 35331, 35207 } },
	{   200, { 34546, 34625, 34511, 34457, 34336 } },
	{   100, { 33087, 33238, 33127, 33104, 32965 } },
	{     0, { 30000, 30000, 30000, 30000, 30000 } },
};

static int qg_current_sign = -1;
module_param(qg_current_sign, int, 0644);
MODULE_PARM_DESC(qg_current_sign,
	"Multiplier from qcom_qg CURRENT_NOW to kernel convention "
	"(positive=charging). Default -1; use -2 on unpatched 10A QG kernels.");

static int batt_r_int_mohm = 95;
module_param(batt_r_int_mohm, int, 0644);
MODULE_PARM_DESC(batt_r_int_mohm,
	"Battery DC internal resistance in mOhm for IR compensation "
	"(live-measured RMX3081 default: 95 mOhm with true 10A ADC scaling).");

static int full_uah_override = 0;
module_param(full_uah_override, int, 0644);
MODULE_PARM_DESC(full_uah_override,
	"Optional fixed full-charge capacity lock at 25 C in uAh "
	"(0=auto/learned; setting non-zero disables auto_learn).");

static int learned_full_uah = 0;
module_param(learned_full_uah, int, 0644);
MODULE_PARM_DESC(learned_full_uah,
	"Persisted learned full-charge capacity at 25 C in uAh "
	"(0=factory 4505000; refined automatically by auto_learn).");

static bool auto_learn = true;
module_param(auto_learn, bool, 0644);
MODULE_PARM_DESC(auto_learn,
	"Automatically learn aged capacity on full charge cycles starting <= 20% (default true).");

static int seed_capacity_pct = -1;
module_param(seed_capacity_pct, int, 0644);
MODULE_PARM_DESC(seed_capacity_pct,
	"Optional initial SOC seed in percent (0..100) for reboot restore; "
	"-1=auto from IR-compensated OCV (default).");

static bool use_pon_ocv = false;
module_param(use_pon_ocv, bool, 0644);
MODULE_PARM_DESC(use_pon_ocv,
	"Allow PMIC VOLTAGE_OCV seed if within 150 mV of IR-comp V_avg (default false).");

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

static int last_temp_dc = DEFAULT_TEMP_DC;
static struct power_supply *shim_psy;
static bool shim_published;
static DEFINE_MUTEX(publish_lock);
static DEFINE_MUTEX(status_lock);
static DEFINE_MUTEX(fg_lock);
static int last_status = POWER_SUPPLY_STATUS_UNKNOWN;

/* Coulomb counter state (protected by fg_lock) */
static bool fg_initialized;
static s64 fg_base_full_uah = DEFAULT_DESIGN_UAH;
static s64 fg_full_uah = DEFAULT_DESIGN_UAH;
static s64 fg_charge_uah;
static s64 fg_rem_ua_ms;
static u64 fg_last_ns;
static u64 fg_last_ocv_ns;
static bool fg_learn_active;
static int fg_learn_start_bp;
static s64 fg_learn_delta_uah;
static int fg_last_seed_uv;
static int fg_last_seed_temp_dc;
static const char *fg_seed_src = "none";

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

static int read_temp_dc(void)
{
	union power_supply_propval val = {0};

	if (!read_prop(QG_NAME, POWER_SUPPLY_PROP_TEMP, &val) &&
	    val.intval >= -200 && val.intval <= 800)
		last_temp_dc = val.intval;
	return last_temp_dc;
}

static void get_temp_interp(int temp_dc, int *idx_lo, int *idx_hi,
			    int *frac_num, int *frac_den)
{
	int i;

	if (temp_dc <= rmx3081_temp_cols_dc[0]) {
		*idx_lo = 0;
		*idx_hi = 0;
		*frac_num = 0;
		*frac_den = 1;
		return;
	}
	for (i = 0; i < NUM_OCV_TEMPS - 1; i++) {
		int t0 = rmx3081_temp_cols_dc[i];
		int t1 = rmx3081_temp_cols_dc[i + 1];

		if (temp_dc <= t1) {
			*idx_lo = i;
			*idx_hi = i + 1;
			*frac_num = temp_dc - t0;
			*frac_den = t1 - t0;
			return;
		}
	}
	*idx_lo = NUM_OCV_TEMPS - 1;
	*idx_hi = NUM_OCV_TEMPS - 1;
	*frac_num = 0;
	*frac_den = 1;
}

static int lut_v100_at_temp(int row, int idx_lo, int idx_hi,
			    int frac_num, int frac_den)
{
	int v0 = rmx3081_ocv_lut[row].v100[idx_lo];
	int v1 = rmx3081_ocv_lut[row].v100[idx_hi];

	if (idx_lo == idx_hi)
		return v0;
	return v0 + (int)div64_s64((s64)(v1 - v0) * frac_num, frac_den);
}

/* Returns SOC in basis points (0..10000 = 0.00%..100.00%) */
static int ocv_uv_temp_to_soc_bp(int uv, int temp_dc)
{
	int idx_lo, idx_hi, frac_num, frac_den;
	int v100_target = uv / 100;
	int hi_v, lo_v, i;

	get_temp_interp(temp_dc, &idx_lo, &idx_hi, &frac_num, &frac_den);

	hi_v = lut_v100_at_temp(0, idx_lo, idx_hi, frac_num, frac_den);
	if (v100_target >= hi_v)
		return 10000;

	for (i = 0; i < NUM_OCV_ROWS - 1; i++) {
		hi_v = lut_v100_at_temp(i, idx_lo, idx_hi, frac_num, frac_den);
		lo_v = lut_v100_at_temp(i + 1, idx_lo, idx_hi, frac_num, frac_den);

		if (v100_target >= lo_v) {
			int hi_bp = rmx3081_ocv_lut[i].soc_bp;
			int lo_bp = rmx3081_ocv_lut[i + 1].soc_bp;
			s64 num;

			if (hi_v <= lo_v)
				return hi_bp;
			num = (s64)(v100_target - lo_v) * (hi_bp - lo_bp);
			return lo_bp + (int)div64_s64(num, hi_v - lo_v);
		}
	}
	return 0;
}

static s64 effective_full_uah_at_temp(int temp_dc)
{
	int idx_lo, idx_hi, frac_num, frac_den;
	int f0, f1, fcc_mah;
	s64 base = fg_base_full_uah;

	if (full_uah_override >= 1000000 && full_uah_override <= 8000000)
		base = full_uah_override;

	get_temp_interp(temp_dc, &idx_lo, &idx_hi, &frac_num, &frac_den);
	f0 = rmx3081_fcc_mah[idx_lo];
	f1 = rmx3081_fcc_mah[idx_hi];
	if (idx_lo == idx_hi)
		fcc_mah = f0;
	else
		fcc_mah = f0 + (int)div64_s64((s64)(f1 - f0) * frac_num, frac_den);

	return div64_s64(base * fcc_mah, 4505LL);
}

static int normalized_prop_ua(enum power_supply_property prop, int *out)
{
	union power_supply_propval val = {0};
	int sign = qg_current_sign ? qg_current_sign : 1;
	int rc;

	if (prop == POWER_SUPPLY_PROP_CURRENT_NOW && sim_current_ua != INT_MIN) {
		*out = sim_current_ua;
		return 0;
	}

	rc = read_prop(QG_NAME, prop, &val);
	if (rc)
		return rc;
	*out = val.intval * sign;
	return 0;
}

static int fg_init_locked(void)
{
	union power_supply_propval v_ocv = {0}, v_avg = {0}, v_now = {0}, full = {0};
	int i_avg_ua = 0, i_now_ua = 0, temp_dc;
	int v_ref, i_ref, v_ocv_est, seed_uv, soc_bp;
	bool have_est = false;

	if (learned_full_uah >= LEARN_MIN_FULL_UAH &&
	    learned_full_uah <= LEARN_MAX_FULL_UAH)
		fg_base_full_uah = learned_full_uah;
	else if (!read_prop(QG_NAME, POWER_SUPPLY_PROP_CHARGE_FULL, &full) &&
		 full.intval >= LEARN_MIN_FULL_UAH &&
		 full.intval <= LEARN_MAX_FULL_UAH)
		fg_base_full_uah = full.intval;
	else
		fg_base_full_uah = DEFAULT_DESIGN_UAH;

	temp_dc = read_temp_dc();
	fg_full_uah = effective_full_uah_at_temp(temp_dc);

	/* Build live IR-compensated OCV estimate (prefer V_now/I_now paired sample when available) */
	if (!read_prop(QG_NAME, POWER_SUPPLY_PROP_VOLTAGE_NOW, &v_now) &&
	    !normalized_prop_ua(POWER_SUPPLY_PROP_CURRENT_NOW, &i_now_ua) &&
	    v_now.intval >= 3000000 && v_now.intval <= 4600000) {
		v_ref = v_now.intval;
		i_ref = i_now_ua;
		v_ocv_est = v_ref - (int)div64_s64((s64)i_ref * batt_r_int_mohm, 1000);
		have_est = true;
	} else if (!read_prop(QG_NAME, POWER_SUPPLY_PROP_VOLTAGE_AVG, &v_avg) &&
		   v_avg.intval >= 3000000 && v_avg.intval <= 4600000) {
		normalized_prop_ua(POWER_SUPPLY_PROP_CURRENT_AVG, &i_avg_ua);
		v_ref = v_avg.intval;
		i_ref = i_avg_ua;
		v_ocv_est = v_ref - (int)div64_s64((s64)i_ref * batt_r_int_mohm, 1000);
		have_est = true;
	}

	if (seed_capacity_pct >= 0 && seed_capacity_pct <= 100) {
		soc_bp = seed_capacity_pct * 100;
		seed_uv = have_est ? v_ocv_est : 0;
		fg_seed_src = "seed_capacity_pct";
	} else if (use_pon_ocv &&
		   !read_prop(QG_NAME, POWER_SUPPLY_PROP_VOLTAGE_OCV, &v_ocv) &&
		   v_ocv.intval >= 3000000 && v_ocv.intval <= 4550000 &&
		   (!have_est || abs(v_ocv.intval - v_ocv_est) <= OCV_SEED_MAX_ERR_UV)) {
		seed_uv = v_ocv.intval;
		soc_bp = ocv_uv_temp_to_soc_bp(seed_uv, temp_dc);
		fg_seed_src = "pon_ocv";
	} else if (have_est) {
		if (!read_prop(QG_NAME, POWER_SUPPLY_PROP_VOLTAGE_OCV, &v_ocv) &&
		    abs(v_ocv.intval - v_ocv_est) > OCV_SEED_MAX_ERR_UV) {
			pr_warn("rmx3081_battery_status: rejecting stale VOLTAGE_OCV=%d uV (est=%d uV, diff=%d mV)\n",
				v_ocv.intval, v_ocv_est,
				(v_ocv.intval - v_ocv_est) / 1000);
		}
		seed_uv = v_ocv_est;
		soc_bp = ocv_uv_temp_to_soc_bp(seed_uv, temp_dc);
		fg_seed_src = "ir_comp_live";
	} else {
		return -ENODEV;
	}

	fg_charge_uah = div64_s64(fg_full_uah * soc_bp, 10000LL);
	fg_rem_ua_ms = 0;
	fg_last_ns = ktime_get_boottime_ns();
	fg_last_ocv_ns = fg_last_ns;
	fg_learn_active = false;
	fg_learn_start_bp = 0;
	fg_learn_delta_uah = 0;
	fg_last_seed_uv = seed_uv;
	fg_last_seed_temp_dc = temp_dc;
	fg_initialized = true;

	pr_info("rmx3081_battery_status: v3.3 seeded via %s from %d uV @ %d.%d C (R_int=%d mOhm, base_full=%lld uAh) -> %d.%02d%% (%lld / %lld uAh)\n",
		fg_seed_src, seed_uv, temp_dc / 10, abs(temp_dc % 10),
		batt_r_int_mohm, fg_base_full_uah, soc_bp / 100, soc_bp % 100,
		fg_charge_uah, fg_full_uah);
	return 0;
}

static void fg_update_locked(void)
{
	union power_supply_propval v_now = {0};
	int i_now_ua = 0, temp_dc;
	u64 now_ns;
	s64 dt_ms, total_ua_ms, delta_uah, new_full_uah;
	int v_ocv_est, ocv_bp;
	s64 ocv_uah, err_uah;

	if (!fg_initialized && fg_init_locked())
		return;

	now_ns = ktime_get_boottime_ns();
	if (now_ns <= fg_last_ns)
		return;

	dt_ms = (s64)div_u64(now_ns - fg_last_ns, 1000000ULL);
	if (dt_ms <= 0)
		return;
	fg_last_ns = now_ns;

	temp_dc = read_temp_dc();
	new_full_uah = effective_full_uah_at_temp(temp_dc);
	if (new_full_uah != fg_full_uah && fg_full_uah > 0) {
		fg_charge_uah = div64_s64(fg_charge_uah * new_full_uah, fg_full_uah);
		fg_full_uah = new_full_uah;
	}

	/*
	 * Use live CURRENT_NOW rather than qcom_qg's slow FIFO CURRENT_AVG,
	 * which lags by 20-30+ seconds across charge/load transitions.
	 */
	if (normalized_prop_ua(POWER_SUPPLY_PROP_CURRENT_NOW, &i_now_ua))
		return;

	/* Coulomb count: uA * ms / 3,600,000 = uAh (preserve sub-uAh remainder) */
	total_ua_ms = fg_rem_ua_ms + (s64)i_now_ua * dt_ms;
	delta_uah = div64_s64(total_ua_ms, 3600000LL);
	fg_rem_ua_ms = total_ua_ms - delta_uah * 3600000LL;
	fg_charge_uah += delta_uah;

	/* Track qualifying charge cycles (starting <= 20%) for dynamic capacity learning */
	if (auto_learn && full_uah_override == 0 && fg_full_uah > 0) {
		int cur_bp = (int)div64_s64(fg_charge_uah * 10000LL, fg_full_uah);

		if (!fg_learn_active && i_now_ua > CHG_ENTER_UA &&
		    cur_bp <= LEARN_START_MAX_BP) {
			fg_learn_active = true;
			fg_learn_start_bp = max(cur_bp, 0);
			fg_learn_delta_uah = 0;
			pr_info("rmx3081_battery_status: capacity learning started at %d.%02d%%\n",
				fg_learn_start_bp / 100, fg_learn_start_bp % 100);
		}
		if (fg_learn_active) {
			fg_learn_delta_uah += delta_uah;
			if (fg_learn_delta_uah < -50000LL) {
				/* Aborted/discharged below start point; reset */
				fg_learn_active = false;
			}
		}
	} else {
		fg_learn_active = false;
	}

	/* Gentle IR-compensated OCV drift correction with paired live (V_now, I_now) */
	if (!read_prop(QG_NAME, POWER_SUPPLY_PROP_VOLTAGE_NOW, &v_now) &&
	    v_now.intval >= 3000000 && v_now.intval <= 4600000) {
		v_ocv_est = v_now.intval -
			    (int)div64_s64((s64)i_now_ua * batt_r_int_mohm, 1000);
		ocv_bp = ocv_uv_temp_to_soc_bp(v_ocv_est, temp_dc);
		ocv_uah = div64_s64(fg_full_uah * ocv_bp, 10000LL);
		err_uah = ocv_uah - fg_charge_uah;

		if (abs(i_now_ua) < REST_CURRENT_UA &&
		    now_ns - fg_last_ocv_ns >= OCV_DRIFT_INTERVAL_NS) {
			/*
			 * Time-gated near-rest OCV drift correction (~2% every 10s).
			 * Never pull SOC upward while discharging (avoids post-unplug
			 * polarization climbs) or downward while charging.
			 */
			if ((i_now_ua < 0 && err_uah < 0) ||
			    (i_now_ua > 0 && err_uah > 0) ||
			    i_now_ua == 0) {
				fg_charge_uah += div64_s64(err_uah, OCV_MAX_STEP_DENOM);
			}
			fg_last_ocv_ns = now_ns;
		}

		/* Full-charge taper convergence (4.40 V float, <100 mA -> 100% Full) */
		if (v_now.intval >= FULL_TAPER_UV &&
		    i_now_ua > 0 && i_now_ua < FULL_TAPER_UA) {
			if (fg_learn_active && fg_learn_delta_uah > 0 &&
			    fg_learn_start_bp <= LEARN_START_MAX_BP) {
				s64 span_bp = 10000LL - fg_learn_start_bp;
				s64 implied_uah = div64_s64(fg_learn_delta_uah * 10000LL,
							    span_bp);
				s64 prev_base = fg_base_full_uah;

				implied_uah = clamp(implied_uah,
						    LEARN_MIN_FULL_UAH,
						    LEARN_MAX_FULL_UAH);
				if (learned_full_uah == 0)
					fg_base_full_uah = implied_uah;
				else
					fg_base_full_uah = div64_s64(prev_base * 3 + implied_uah, 4);

				learned_full_uah = (int)fg_base_full_uah;
				fg_full_uah = effective_full_uah_at_temp(temp_dc);
				fg_learn_active = false;
				pr_info("rmx3081_battery_status: learned capacity %lld uAh (cycle +%lld uAh from %d.%02d%%, implied %lld uAh)\n",
					fg_base_full_uah, fg_learn_delta_uah,
					fg_learn_start_bp / 100, fg_learn_start_bp % 100,
					implied_uah);
			}
			fg_charge_uah += div64_s64(fg_full_uah - fg_charge_uah, 10);
		}

		/* Empty cutoff (matches stock Android qcom,vbatt-cutoff-mv = 3200 mV) */
		if (i_now_ua < 0 && v_now.intval <= EMPTY_CUTOFF_UV)
			fg_charge_uah = 0;
	}

	if (fg_charge_uah < 0)
		fg_charge_uah = 0;
	else if (fg_charge_uah > fg_full_uah)
		fg_charge_uah = fg_full_uah;
}

static int fg_get_capacity_pct(void)
{
	int pct;

	mutex_lock(&fg_lock);
	fg_update_locked();
	if (!fg_initialized || fg_full_uah <= 0) {
		mutex_unlock(&fg_lock);
		return -ENODEV;
	}
	pct = (int)div64_s64(fg_charge_uah * 100 + fg_full_uah / 2, fg_full_uah);
	mutex_unlock(&fg_lock);

	if (pct < 0)
		pct = 0;
	else if (pct > 100)
		pct = 100;
	return pct;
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
		bool online;
		int ua, cap;

		rc = normalized_prop_ua(POWER_SUPPLY_PROP_CURRENT_NOW, &ua);
		if (rc)
			return rc;
		cap = fg_get_capacity_pct();
		if (cap < 0)
			return cap;
		online = input_online();
		mutex_lock(&status_lock);
		val->intval = classify_status(ua, cap, online);
		mutex_unlock(&status_lock);
		return 0;
	}
	case POWER_SUPPLY_PROP_CAPACITY: {
		int cap = fg_get_capacity_pct();

		if (cap < 0)
			return cap;
		val->intval = cap;
		return 0;
	}
	case POWER_SUPPLY_PROP_CHARGE_NOW:
		mutex_lock(&fg_lock);
		fg_update_locked();
		val->intval = (int)fg_charge_uah;
		mutex_unlock(&fg_lock);
		return 0;
	case POWER_SUPPLY_PROP_CHARGE_FULL:
		mutex_lock(&fg_lock);
		fg_update_locked();
		val->intval = (int)fg_full_uah;
		mutex_unlock(&fg_lock);
		return 0;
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
	POWER_SUPPLY_PROP_CHARGE_NOW,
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

	mutex_lock(&fg_lock);
	fg_init_locked();
	mutex_unlock(&fg_lock);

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
	if (shim_published) {
		mutex_lock(&fg_lock);
		fg_update_locked();
		mutex_unlock(&fg_lock);
		power_supply_changed(shim_psy);
	}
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
MODULE_AUTHOR("Adine Vikash <hello@adinetech.com>; upstream concept by asidko");
MODULE_DESCRIPTION("RMX3081 factory 56-pt OCV + coulomb-counter fuel gauge shim");
MODULE_VERSION("3.3");
MODULE_SOFTDEP("pre: qcom_qg tcpm");
