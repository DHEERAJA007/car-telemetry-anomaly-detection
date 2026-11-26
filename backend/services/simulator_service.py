"""Synthetic telemetry generator for the virtual vehicle AUTO-001.

Used to seed demo data, to drive `flask simulate`, and to build the synthetic
training/evaluation set for the anomaly model. Values are plausible for a
petrol passenger car but are NOT recorded from a real vehicle.
"""
import numpy as np
import pandas as pd

FEATURES = ["speed_kmh", "rpm", "coolant_temp_c", "tyre_pressure_psi", "battery_voltage_v"]

# Approximate engine rpm per km/h in each gear for a 6-speed manual.
GEAR_RPM_PER_KMH = [120, 70, 48, 36, 29, 24]

NORMAL_SCENARIOS = ("parked", "cold_start", "normal_idle", "normal_city", "normal_highway")
ANOMALY_SCENARIOS = (
    "overheating",          # rule + ML
    "low_tyre",             # rule + ML
    "battery_undervoltage", # rule + ML
    "charging_overvoltage", # rule + ML
    "over_rev",             # rule + ML
    "drivetrain_slip",      # high rpm for road speed, below rule thresholds: ML only
    "speed_rpm_mismatch",   # high speed with idle rpm, e.g. a stuck sensor: ML only
)
SCENARIOS = NORMAL_SCENARIOS + ANOMALY_SCENARIOS


def _rpm_for_speed(speed, rng):
    if speed < 3:
        return rng.uniform(700, 900)
    # Pick the highest gear that keeps the engine above ~1300 rpm, like a calm driver.
    for ratio in reversed(GEAR_RPM_PER_KMH):
        rpm = speed * ratio
        if rpm >= 1300:
            return min(rpm * rng.uniform(0.95, 1.05), 4500)
    return speed * GEAR_RPM_PER_KMH[0]


def _normal_reading(profile, rng):
    tyre = rng.normal(33, 0.8)
    if profile == "parked":
        return {"speed_kmh": 0.0, "rpm": 0.0, "coolant_temp_c": rng.uniform(15, 40),
                "tyre_pressure_psi": tyre, "battery_voltage_v": rng.uniform(12.3, 12.75)}
    if profile == "cold_start":
        speed = rng.uniform(0, 30)
        return {"speed_kmh": speed, "rpm": _rpm_for_speed(speed, rng) + rng.uniform(150, 350),
                "coolant_temp_c": rng.uniform(20, 75), "tyre_pressure_psi": tyre,
                "battery_voltage_v": rng.uniform(13.8, 14.6)}
    speed = {"normal_idle": 0.0,
             "normal_city": rng.uniform(5, 60),
             "normal_highway": rng.uniform(80, 130)}[profile]
    return {"speed_kmh": speed, "rpm": _rpm_for_speed(speed, rng),
            "coolant_temp_c": rng.normal(90, 3), "tyre_pressure_psi": tyre,
            "battery_voltage_v": rng.uniform(13.6, 14.4)}


def generate_reading(scenario="normal_city", rng=None):
    """Return one reading dict (the five sensor fields) for a scenario."""
    if scenario not in SCENARIOS:
        raise ValueError(f"Unknown scenario '{scenario}'")
    rng = rng or np.random.default_rng()

    if scenario in NORMAL_SCENARIOS:
        r = _normal_reading(scenario, rng)
    else:
        r = _normal_reading(rng.choice(["normal_city", "normal_highway"]), rng)
        if scenario == "overheating":
            r["coolant_temp_c"] = rng.uniform(108, 125)
        elif scenario == "low_tyre":
            r["tyre_pressure_psi"] = rng.uniform(15, 26)
        elif scenario == "battery_undervoltage":
            r["battery_voltage_v"] = rng.uniform(10.8, 11.9)
        elif scenario == "charging_overvoltage":
            r["battery_voltage_v"] = rng.uniform(15.1, 16.2)
        elif scenario == "over_rev":
            r["speed_kmh"] = rng.uniform(30, 120)
            r["rpm"] = rng.uniform(6200, 7600)
        elif scenario == "drivetrain_slip":
            r["speed_kmh"] = rng.uniform(15, 40)
            r["rpm"] = rng.uniform(4000, 5500)
        elif scenario == "speed_rpm_mismatch":
            r["speed_kmh"] = rng.uniform(90, 130)
            r["rpm"] = rng.uniform(750, 950)

    return {k: round(float(v), 2) for k, v in r.items()}


def generate_dataset(normal_count=6000, anomaly_count_each=150, seed=42):
    """Labelled synthetic dataset with a fixed train/calibration/test split.

    Normal rows: 70% train, 10% calibration, 20% test.
    Anomalous rows: test only (the model is trained without anomaly labels).
    """
    rng = np.random.default_rng(seed)
    rows = []
    for i in range(normal_count):
        scenario = NORMAL_SCENARIOS[rng.choice(len(NORMAL_SCENARIOS), p=[0.1, 0.1, 0.15, 0.4, 0.25])]
        rows.append({**generate_reading(scenario, rng), "scenario": scenario, "is_anomaly": 0})
    for scenario in ANOMALY_SCENARIOS:
        for _ in range(anomaly_count_each):
            rows.append({**generate_reading(scenario, rng), "scenario": scenario, "is_anomaly": 1})

    df = pd.DataFrame(rows)
    normal_idx = df.index[df.is_anomaly == 0].to_numpy()
    rng.shuffle(normal_idx)
    n_train, n_cal = int(0.7 * len(normal_idx)), int(0.1 * len(normal_idx))
    df["split"] = "test"
    df.loc[normal_idx[:n_train], "split"] = "train"
    df.loc[normal_idx[n_train:n_train + n_cal], "split"] = "calibration"
    return df
