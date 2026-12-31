# SPDX-License-Identifier: GPL-2.0-only
"""Unit tests for RMX3081 power daemons (mocked sysfs, no hardware required)."""

import importlib.machinery
import importlib.util
import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

REPO_ROOT = Path(__file__).resolve().parent.parent


def load_tool(name: str):
    path = REPO_ROOT / "tools" / name
    loader = importlib.machinery.SourceFileLoader(name.replace("-", "_"), str(path))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


pps = load_tool("rmx3081-pps-chg")
vooc = load_tool("rmx3081-vooc-chg")
rev = load_tool("rmx3081-rev-guard")


class TestPpsDaemon(unittest.TestCase):
    def test_parse_pd_num(self):
        self.assertEqual(pps._parse_pd_num("11000 mV"), 11000)
        self.assertEqual(pps._parse_pd_num("5000"), 5000)
        self.assertEqual(pps._parse_pd_num(""), 0)
        self.assertEqual(pps._parse_pd_num("n/a"), 0)

    def test_thermal_ladder_rising_and_hysteresis(self):
        cfg = dict(pps.DEFAULT_CFG)
        tier, ma = pps.compute_pps_thermal_tier_ma(0, 30.0, 45.0, cfg)
        self.assertEqual((tier, ma), (0, 5000))

        # Step up through battery temperature thresholds
        tier, ma = pps.compute_pps_thermal_tier_ma(tier, cfg["tbat_step1_c"], 45.0, cfg)
        self.assertEqual((tier, ma), (1, 4000))
        tier, ma = pps.compute_pps_thermal_tier_ma(tier, cfg["tbat_step2_c"], 45.0, cfg)
        self.assertEqual((tier, ma), (2, 3000))
        tier, ma = pps.compute_pps_thermal_tier_ma(tier, cfg["tbat_step3_c"], 45.0, cfg)
        self.assertEqual((tier, ma), (3, 2000))

        # Must hold tier 3 inside hysteresis deadband
        tier, ma = pps.compute_pps_thermal_tier_ma(tier, cfg["tbat_step3_resume_c"] + 0.2, 50.0, cfg)
        self.assertEqual((tier, ma), (3, 2000))

        # Recover fully only when both tbat and tdie clear resume thresholds
        tier, ma = pps.compute_pps_thermal_tier_ma(tier, 35.0, 50.0, cfg)
        self.assertEqual((tier, ma), (0, 5000))

    def test_thermal_ladder_respects_die_temp_and_cfg_bounds(self):
        cfg = dict(pps.DEFAULT_CFG, max_pps_ma=3500, min_pps_ma=2500)
        tier, ma = pps.compute_pps_thermal_tier_ma(0, 30.0, cfg["tdie_hot_c"], cfg)
        self.assertEqual(tier, 3)
        self.assertEqual(ma, 2500)  # clamped to min_pps_ma

        tier, ma = pps.compute_pps_thermal_tier_ma(0, 30.0, 50.0, cfg)
        self.assertEqual((tier, ma), (0, 3500))  # clamped to max_pps_ma

    def test_detect_pps_apdo_selects_highest_current(self):
        fake_data = {
            "/apdo1/maximum_voltage": "11000",
            "/apdo1/maximum_current": "3000",
            "/apdo2/maximum_voltage": "21000",
            "/apdo2/maximum_current": "5000",
            "/apdo3/maximum_voltage": "5000",   # below 9000 mV floor
            "/apdo3/maximum_current": "6000",
        }
        with mock.patch.object(pps.glob, "glob", return_value=["/apdo1", "/apdo2", "/apdo3"]), \
             mock.patch.object(pps, "rd_sys", side_effect=lambda p, d="": fake_data.get(p, d)):
            self.assertEqual(pps.detect_pps_apdo(), (True, 21000, 5000))

    def test_detect_pps_apdo_none(self):
        with mock.patch.object(pps.glob, "glob", return_value=[]):
            self.assertEqual(pps.detect_pps_apdo(), (False, 0, 0))


class TestVoocDaemon(unittest.TestCase):
    def test_thermal_ladder_and_max_level_clamp(self):
        cfg = dict(vooc.DEFAULT_CFG, max_level=8)
        tier, lvl = vooc.compute_vooc_thermal_tier_level(0, 30.0, 40.0, cfg)
        self.assertEqual((tier, lvl), (0, 8))

        tier, lvl = vooc.compute_vooc_thermal_tier_level(tier, cfg["tbat_step1_c"], 40.0, cfg)
        self.assertEqual((tier, lvl), (1, 7))
        tier, lvl = vooc.compute_vooc_thermal_tier_level(tier, 30.0, cfg["tdie_warn_c"], cfg)
        self.assertEqual((tier, lvl), (2, 5))
        tier, lvl = vooc.compute_vooc_thermal_tier_level(tier, 30.0, cfg["tdie_hot_c"], cfg)
        self.assertEqual((tier, lvl), (3, 3))

        # High die temp prevents cooling recovery even if battery is cool
        tier, lvl = vooc.compute_vooc_thermal_tier_level(tier, 30.0, cfg["tdie_hot_c"] - 1.0, cfg)
        self.assertEqual((tier, lvl), (3, 3))

    def test_soc_temp_reply_byte_bands(self):
        self.assertEqual(vooc.soc_temp_reply_byte(20, 2.0), (0 << 4) | 0)
        self.assertEqual(vooc.soc_temp_reply_byte(50, 10.0), (0 << 4) | 1)
        self.assertEqual(vooc.soc_temp_reply_byte(60, 14.0), (1 << 4) | 2)
        self.assertEqual(vooc.soc_temp_reply_byte(80, 20.0), (2 << 4) | 3)
        self.assertEqual(vooc.soc_temp_reply_byte(92, 30.0), (3 << 4) | 4)

    def test_coexistence_gate_pd_and_dcp(self):
        with tempfile.NamedTemporaryFile("w", delete=False) as tf:
            json.dump({"mode": "idle", "has_pps": False}, tf)
            pps_state = tf.name
        try:
            with mock.patch.object(vooc, "PPS_STATE_PATH", pps_state):
                # Fixed PD active -> must block SuperVOOC
                with mock.patch.object(vooc, "rd_int", return_value=1), \
                     mock.patch.object(vooc, "rd_sys", return_value="USB_PD [PD]"):
                    self.assertTrue(vooc.is_usb_pd_active())

                # Plain DCP wall brick, no PD -> allowed
                with mock.patch.object(vooc, "rd_int", return_value=1), \
                     mock.patch.object(vooc, "rd_sys", return_value="Unknown [DCP]"):
                    self.assertTrue(vooc.is_dcp_wall_brick())

                # PC SDP port -> must block SuperVOOC
                with mock.patch.object(vooc, "rd_int", return_value=1), \
                     mock.patch.object(vooc, "rd_sys", return_value="[SDP] DCP"):
                    self.assertFalse(vooc.is_dcp_wall_brick())

                # Offline charger -> blocked
                with mock.patch.object(vooc, "rd_int", return_value=0), \
                     mock.patch.object(vooc, "rd_sys", return_value="[DCP]"):
                    self.assertFalse(vooc.is_dcp_wall_brick())
        finally:
            os.unlink(pps_state)

    def test_coexistence_gate_blocks_when_pps_active(self):
        with tempfile.NamedTemporaryFile("w", delete=False) as tf:
            json.dump({"mode": "active", "has_pps": True}, tf)
            pps_state = tf.name
        try:
            with mock.patch.object(vooc, "PPS_STATE_PATH", pps_state), \
                 mock.patch.object(vooc, "rd_int", return_value=0):
                self.assertTrue(vooc.is_usb_pd_active())
        finally:
            os.unlink(pps_state)


class TestRevGuardSysfs(unittest.TestCase):
    def test_sc8541_otg_bypass_sysfs_lifecycle(self):
        with tempfile.TemporaryDirectory() as td:
            mode_file = Path(td) / "mode"
            mode_file.write_text("bypass\n")
            with mock.patch.object(rev, "SC8541_MODE_PATH", mode_file):
                otg = rev.SC8541OtgBypass()
                self.assertTrue(otg.use_sysfs)
                self.assertTrue(otg.available())

                otg.ensure_enabled()
                self.assertEqual(mode_file.read_text().strip(), "otg_bypass")
                self.assertTrue(otg.active)

                otg.disable()
                self.assertEqual(mode_file.read_text().strip(), "bypass")
                self.assertFalse(otg.active)


if __name__ == "__main__":
    unittest.main()
