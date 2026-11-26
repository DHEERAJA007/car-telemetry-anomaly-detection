"""Train the anomaly model (Isolation Forest + learned operating envelope).

Data: synthetic telemetry from services/simulator_service.py (see
docs/dataset_sources.md). It is labelled synthetic data, not recorded car data.

Usage (from backend/):
    python ml/train_model.py                 # regenerate data/sample_telemetry.csv and train
    python ml/train_model.py --use-existing  # train on the existing CSV
"""
import argparse
import json
import sys
from datetime import datetime, timezone
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BACKEND_DIR))

import joblib  # noqa: E402
import numpy as np  # noqa: E402
import pandas as pd  # noqa: E402
from sklearn.ensemble import IsolationForest  # noqa: E402
from sklearn.pipeline import make_pipeline  # noqa: E402
from sklearn.preprocessing import StandardScaler  # noqa: E402

from services.anomaly_service import (MODEL_FEATURES, add_model_features,  # noqa: E402
                                      in_scope_mask, learn_envelope)
from services.simulator_service import generate_dataset  # noqa: E402

DATA_PATH = BACKEND_DIR / "data" / "sample_telemetry.csv"
ARTIFACT_DIR = BACKEND_DIR / "ml" / "artifacts"
MODEL_PATH = ARTIFACT_DIR / "isolation_forest.joblib"
# Threshold = this percentile of pattern scores on held-out normal data,
# i.e. a target false-positive rate of about 2% on normal driving.
CALIBRATION_PERCENTILE = 98.0


def train(df, seed=42):
    df = add_model_features(df[in_scope_mask(df)])
    train_df = df[df.split == "train"]
    cal_df = df[df.split == "calibration"]
    assert (train_df.is_anomaly == 0).all(), "training data must be normal-only"

    pipeline = make_pipeline(
        StandardScaler(),
        IsolationForest(n_estimators=300, max_samples=1024, contamination="auto",
                        random_state=seed),
    )
    pipeline.fit(train_df[MODEL_FEATURES].to_numpy())

    cal_scores = -pipeline.decision_function(cal_df[MODEL_FEATURES].to_numpy())
    threshold = float(np.percentile(cal_scores, CALIBRATION_PERCENTILE))

    return {
        "pipeline": pipeline,
        "threshold": threshold,
        "envelope": learn_envelope(train_df),
        "features": MODEL_FEATURES,
        "feature_stats": {f: {"mean": float(train_df[f].mean()), "std": float(train_df[f].std())}
                          for f in MODEL_FEATURES},
        "trained_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "dataset": "synthetic simulator data (not recorded vehicle telemetry)",
        "train_rows": int(len(train_df)),
        "calibration_rows": int(len(cal_df)),
        "calibration_percentile": CALIBRATION_PERCENTILE,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--use-existing", action="store_true", help="train on the existing CSV")
    parser.add_argument("--seed", type=int, default=42)
    args = parser.parse_args()

    if args.use_existing and DATA_PATH.exists():
        df = pd.read_csv(DATA_PATH)
        print(f"Loaded {len(df)} rows from {DATA_PATH}")
    else:
        df = generate_dataset(seed=args.seed)
        DATA_PATH.parent.mkdir(parents=True, exist_ok=True)
        df.to_csv(DATA_PATH, index=False)
        print(f"Generated {len(df)} rows -> {DATA_PATH}")

    bundle = train(df, seed=args.seed)
    ARTIFACT_DIR.mkdir(parents=True, exist_ok=True)
    joblib.dump(bundle, MODEL_PATH)
    print(f"Saved model -> {MODEL_PATH}")
    print(json.dumps({k: bundle[k] for k in ("threshold", "trained_at", "dataset", "train_rows",
                                             "calibration_rows")}, indent=2))
    print("Run `python ml/evaluate_model.py` for held-out metrics.")


if __name__ == "__main__":
    main()
