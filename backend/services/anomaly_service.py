"""ML anomaly detection: Isolation Forest plus a learned operating envelope.

Two data-driven checks, both learned only from normal driving data:
  * pattern  - Isolation Forest score; catches unusual *combinations* such as
               high rpm at low road speed.
  * envelope - a value outside the range seen in training (plus a margin).
               Isolation Forest cannot score values beyond its training range
               as more unusual than the training extremes, so this covers it.

The model only applies to a running, warm engine, which is the operating mode
it was trained on. It flags unusual sensor patterns; it does not diagnose a
specific mechanical fault.
"""
from pathlib import Path

import joblib
import numpy as np
import pandas as pd

SENSOR_FEATURES = ["speed_kmh", "rpm", "coolant_temp_c", "tyre_pressure_psi", "battery_voltage_v"]
MODEL_FEATURES = SENSOR_FEATURES + ["rpm_per_kmh"]
SCOPE_MIN_COOLANT_C = 75.0
ENVELOPE_MARGIN_STD = 0.5

DISCLAIMER = ("ML flags unusual sensor patterns relative to normal training data. "
              "It is not a diagnosis of a specific fault.")
OUT_OF_SCOPE_REASON = (f"Not scored: the model covers a running, warm engine only "
                       f"(rpm > 0 and coolant >= {SCOPE_MIN_COOLANT_C:g} °C).")


def add_model_features(df):
    """rpm_per_kmh captures gearing/slip relationships between rpm and road speed."""
    df = df.copy()
    df["rpm_per_kmh"] = df["rpm"] / (df["speed_kmh"] + 5.0)
    return df


def in_scope_mask(df):
    return (df["rpm"] > 0) & (df["coolant_temp_c"] >= SCOPE_MIN_COOLANT_C)


def learn_envelope(train_df):
    std = train_df[MODEL_FEATURES].std()
    return {f: {"min": float(train_df[f].min() - ENVELOPE_MARGIN_STD * std[f]),
                "max": float(train_df[f].max() + ENVELOPE_MARGIN_STD * std[f])}
            for f in MODEL_FEATURES}


def score_frame(bundle, df):
    """Vectorised scoring for evaluation. Expects in-scope rows.

    Returns (pattern_scores, pattern_flags, envelope_flags).
    """
    df = add_model_features(df)
    x = df[MODEL_FEATURES].to_numpy(dtype=float)
    scores = -bundle["pipeline"].decision_function(x)  # higher = more unusual
    lo = np.array([bundle["envelope"][f]["min"] for f in MODEL_FEATURES])
    hi = np.array([bundle["envelope"][f]["max"] for f in MODEL_FEATURES])
    envelope = ((x < lo) | (x > hi)).any(axis=1)
    return scores, scores > bundle["threshold"], envelope


class AnomalyDetector:
    def __init__(self, bundle=None, error=None):
        self.bundle = bundle
        self.error = error

    @classmethod
    def load(cls, path):
        if not Path(path).exists():
            return cls(error=f"model file not found at {path}; run ml/train_model.py")
        try:
            return cls(bundle=joblib.load(path))
        except Exception as exc:
            return cls(error=f"failed to load model: {exc}")

    @property
    def available(self):
        return self.bundle is not None

    def status(self):
        if not self.available:
            return {"available": False, "reason": self.error}
        return {
            "available": True,
            "trained_at": self.bundle.get("trained_at"),
            "dataset": self.bundle.get("dataset"),
            "threshold": round(float(self.bundle["threshold"]), 4),
            "scope": OUT_OF_SCOPE_REASON.replace("Not scored: the", "The"),
        }

    def score(self, reading):
        if not self.available:
            return {"available": False, "applicable": False, "anomaly_score": None,
                    "is_anomaly": None, "reason": self.error}

        frame = pd.DataFrame([{f: reading[f] for f in SENSOR_FEATURES}])
        if not in_scope_mask(frame).iloc[0]:
            return {"available": True, "applicable": False, "anomaly_score": None,
                    "is_anomaly": None, "reason": OUT_OF_SCOPE_REASON}

        scores, pattern_flags, _ = score_frame(self.bundle, frame)
        values = add_model_features(frame).iloc[0]

        violations, deviations = [], []
        for feature in MODEL_FEATURES:
            value = float(values[feature])
            env = self.bundle["envelope"][feature]
            if not env["min"] <= value <= env["max"]:
                violations.append({"feature": feature, "value": round(value, 2),
                                   "normal_min": round(env["min"], 2),
                                   "normal_max": round(env["max"], 2)})
            stats = self.bundle["feature_stats"][feature]
            z = (value - stats["mean"]) / stats["std"] if stats["std"] else 0.0
            deviations.append({"feature": feature, "value": round(value, 2),
                               "normal_mean": round(stats["mean"], 2), "z_score": round(z, 2)})
        deviations.sort(key=lambda d: abs(d["z_score"]), reverse=True)

        flagged_by = (["pattern"] if pattern_flags[0] else []) + (["envelope"] if violations else [])
        return {
            "available": True,
            "applicable": True,
            "anomaly_score": round(float(scores[0]), 4),
            "threshold": round(float(self.bundle["threshold"]), 4),
            "is_anomaly": bool(flagged_by),
            "flagged_by": flagged_by,
            "envelope_violations": violations,
            "top_deviations": deviations[:3],
            "note": DISCLAIMER,
        }
