"""Evaluate the trained anomaly model on labelled, held-out examples.

Usage (from backend/):
    python ml/evaluate_model.py                 # held-out test split of data/sample_telemetry.csv
    python ml/evaluate_model.py --fresh-seed 7  # an independently generated dataset

Writes ml/artifacts/metrics.json and prints explained examples.
"""
import argparse
import json
import sys
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BACKEND_DIR))

import joblib  # noqa: E402
import pandas as pd  # noqa: E402
from sklearn.metrics import (confusion_matrix, f1_score, precision_score,  # noqa: E402
                             recall_score, roc_auc_score)

from services.anomaly_service import (SENSOR_FEATURES, AnomalyDetector,  # noqa: E402
                                      in_scope_mask, score_frame)
from services.simulator_service import generate_dataset  # noqa: E402

DATA_PATH = BACKEND_DIR / "data" / "sample_telemetry.csv"
MODEL_PATH = BACKEND_DIR / "ml" / "artifacts" / "isolation_forest.joblib"
METRICS_PATH = BACKEND_DIR / "ml" / "artifacts" / "metrics.json"


def _binary_metrics(y, predicted):
    tn, fp, fn, tp = confusion_matrix(y, predicted, labels=[0, 1]).ravel()
    return {
        "precision": round(float(precision_score(y, predicted, zero_division=0)), 4),
        "recall": round(float(recall_score(y, predicted, zero_division=0)), 4),
        "f1": round(float(f1_score(y, predicted, zero_division=0)), 4),
        "false_positive_rate": round(float(fp / (fp + tn)) if (fp + tn) else 0.0, 4),
        "confusion_matrix": {"tn": int(tn), "fp": int(fp), "fn": int(fn), "tp": int(tp)},
    }


def evaluate(bundle, test_df):
    scope = in_scope_mask(test_df)
    df = test_df[scope].copy()
    scores, pattern, envelope = score_frame(bundle, df)
    df["predicted"] = (pattern | envelope).astype(int)
    y = df["is_anomaly"].to_numpy()

    per_scenario = (df.groupby("scenario")
                    .agg(rows=("predicted", "size"), flagged_rate=("predicted", "mean"),
                         is_anomaly=("is_anomaly", "first"))
                    .reset_index())
    return {
        "rows_in_scope": int(len(df)),
        "rows_out_of_scope_not_scored": int((~scope).sum()),
        "anomalous_rows_out_of_scope": int(test_df[~scope].is_anomaly.sum()),
        "normal_rows": int((y == 0).sum()),
        "anomalous_rows": int((y == 1).sum()),
        "threshold": round(float(bundle["threshold"]), 4),
        "combined": _binary_metrics(y, df["predicted"].to_numpy()),
        "pattern_only": {**_binary_metrics(y, pattern.astype(int)),
                         "roc_auc": round(float(roc_auc_score(y, scores)), 4)},
        "envelope_only": _binary_metrics(y, envelope.astype(int)),
        "per_scenario_flagged_rate": [
            {"scenario": r.scenario, "is_anomaly": int(r.is_anomaly), "rows": int(r.rows),
             "flagged_rate": round(float(r.flagged_rate), 4)}
            for r in per_scenario.itertuples()
        ],
    }


def print_report(metrics):
    print("\n=== Held-out evaluation (in-scope rows: running, warm engine) ===")
    for key in ("rows_in_scope", "rows_out_of_scope_not_scored", "anomalous_rows_out_of_scope",
                "normal_rows", "anomalous_rows", "threshold"):
        print(f"{key:>30}: {metrics[key]}")
    for part in ("combined", "pattern_only", "envelope_only"):
        print(f"\n[{part}]")
        for key, value in metrics[part].items():
            print(f"{key:>30}: {value}")
    print("\nFlagged rate per scenario (normal scenarios should be low):")
    for row in metrics["per_scenario_flagged_rate"]:
        kind = "anomaly" if row["is_anomaly"] else "normal "
        print(f"  [{kind}] {row['scenario']:<22} {row['flagged_rate']:.1%} of {row['rows']}")


def explain_examples(bundle, df):
    detector = AnomalyDetector(bundle=bundle)
    print("\n=== Explained examples ===")
    for scenario in ("normal_city", "normal_highway", "overheating", "drivetrain_slip", "parked"):
        rows = df[df.scenario == scenario]
        if rows.empty:
            continue
        reading = rows.iloc[0][SENSOR_FEATURES].astype(float).to_dict()
        result = detector.score(reading)
        print(f"\n{scenario}: {reading}")
        if not result["applicable"]:
            print(f"  {result['reason']}")
            continue
        verdict = f"UNUSUAL ({', '.join(result['flagged_by'])})" if result["is_anomaly"] else "normal"
        print(f"  pattern score={result['anomaly_score']} (threshold {result['threshold']}) -> {verdict}")
        for v in result["envelope_violations"]:
            print(f"  outside envelope: {v['feature']}={v['value']} "
                  f"(normal {v['normal_min']}..{v['normal_max']})")
        for d in result["top_deviations"]:
            print(f"  {d['feature']:<18} value={d['value']:<9} normal_mean={d['normal_mean']:<9} "
                  f"z={d['z_score']}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fresh-seed", type=int, help="evaluate on a newly generated dataset")
    args = parser.parse_args()

    bundle = joblib.load(MODEL_PATH)
    if args.fresh_seed is not None:
        test_df = generate_dataset(normal_count=2000, anomaly_count_each=100, seed=args.fresh_seed)
        label = f"fresh synthetic dataset (seed {args.fresh_seed})"
    else:
        df = pd.read_csv(DATA_PATH)
        test_df, label = df[df.split == "test"], "held-out test split of sample_telemetry.csv"

    metrics = evaluate(bundle, test_df)
    metrics["evaluated_on"] = label
    print(f"Evaluating on: {label}")
    print_report(metrics)
    explain_examples(bundle, test_df)

    METRICS_PATH.write_text(json.dumps(metrics, indent=2))
    print(f"\nSaved metrics -> {METRICS_PATH}")


if __name__ == "__main__":
    main()
