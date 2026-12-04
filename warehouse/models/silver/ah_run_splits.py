"""Per-mile splits rebuilt from the watch's raw distance samples.

This is the one silver model in Python rather than SQL, on purpose. Walking a
cumulative distance track to find where each mile ends, then subtracting the
paused time inside that mile, is a loop over ordered samples. SQL can do it,
but the result is harder to read than the loop below. dbt runs Python models
in the same DuckDB, so it still sits in the lineage graph with everything else.

Why rebuild splits at all: HealthKit never exposes per-mile splits, and the
watch's sensor-fused distance stays accurate through GPS dropouts.
"""

import numpy as np
import pandas as pd


def _utc(ts) -> pd.Timestamp:
    ts = pd.Timestamp(ts)
    return ts.tz_localize("UTC") if ts.tzinfo is None else ts.tz_convert("UTC")


def _pause_intervals(events: pd.DataFrame, workout_id: int) -> list[tuple]:
    ev = events[
        (events["workout_id"] == workout_id) & events["event_type"].isin(["Pause", "Resume"])
    ].sort_values("event_ts")
    pauses, pause_start = [], None
    for _, e in ev.iterrows():
        if e["event_type"] == "Pause":
            pause_start = e["event_ts"]
        elif pause_start is not None:
            pauses.append((pause_start, e["event_ts"]))
            pause_start = None
    return pauses


def _moving_seconds(t0, t1, pauses) -> float:
    total = (t1 - t0).total_seconds()
    for p0, p1 in pauses:
        overlap = (min(t1, p1) - max(t0, p0)).total_seconds()
        if overlap > 0:
            total -= overlap
    return total


def model(dbt, session):
    dbt.config(materialized="table")

    runs = dbt.ref("ah_runs").df()
    records = (
        dbt.ref("stg_ah__records")
        .filter("record_type in ('DistanceWalkingRunning', 'HeartRate', 'RunningPower')")
        .project("record_type, source_name, unit, start_ts, end_ts, value_num")
        .df()
    )
    events = dbt.ref("stg_ah__workout_events").df()

    records["end_ts"] = pd.to_datetime(records["end_ts"], utc=True)
    events["event_ts"] = pd.to_datetime(events["event_ts"], utc=True)
    runs["start_ts"] = pd.to_datetime(runs["start_ts"], utc=True)
    runs["end_ts"] = pd.to_datetime(runs["end_ts"], utc=True)

    dist = records[records["record_type"] == "DistanceWalkingRunning"]
    hr = records[records["record_type"] == "HeartRate"]
    power = records[records["record_type"] == "RunningPower"]

    rows = []
    for _, run in runs.iterrows():
        segs = [(_utc(s["start_ts"]), _utc(s["end_ts"])) for s in run["segments"]]

        # One distance track across the run's segments. Watch GPS, a treadmill
        # belt (GymKit) and the phone can all log distance for the same run, and
        # the best one differs per segment, so take the source with the most
        # distance within each segment and join the segments end to end.
        seg_values, seg_times = [], []
        for s0, s1 in segs:
            d = dist[(dist["end_ts"] >= s0) & (dist["end_ts"] <= s1)]
            if d.empty:
                continue
            best = d.groupby("source_name")["value_num"].sum().idxmax()
            d = d[d["source_name"] == best].sort_values("end_ts")
            vals = d["value_num"].to_numpy()
            if d["unit"].iloc[0] == "km":
                vals = vals * 0.621371
            seg_values.append(vals)
            seg_times.append(d["end_ts"].to_numpy())
        if not seg_values:
            continue
        times = np.concatenate(seg_times)
        cum_mi = np.concatenate(seg_values).cumsum()

        n_miles = int(cum_mi[-1])
        if n_miles == 0:
            continue
        idx = np.searchsorted(cum_mi, np.arange(1, n_miles + 1))
        boundary_times = pd.to_datetime(times[np.minimum(idx, len(times) - 1)], utc=True)

        # Paused time = each segment's own pause events, plus the gaps between
        # stitched segments, so a mile that spans a gap isn't counted as moving.
        pauses = []
        for seg_id in run["segment_ids"]:
            pauses.extend(_pause_intervals(events, seg_id))
        for (_, prev_end), (next_start, _) in zip(segs, segs[1:]):
            pauses.append((prev_end, next_start))

        run_hr = hr[(hr["end_ts"] >= run["start_ts"]) & (hr["end_ts"] <= run["end_ts"])]
        run_pw = power[(power["end_ts"] >= run["start_ts"]) & (power["end_ts"] <= run["end_ts"])]

        prev_t = run["start_ts"]
        for mile, t in enumerate(boundary_times, start=1):
            moving_s = _moving_seconds(prev_t, t, pauses)
            mile_hr = run_hr[(run_hr["end_ts"] > prev_t) & (run_hr["end_ts"] <= t)]["value_num"]
            mile_pw = run_pw[(run_pw["end_ts"] > prev_t) & (run_pw["end_ts"] <= t)]["value_num"]
            rows.append(
                {
                    "workout_id": int(run["workout_id"]),
                    "mile": mile,
                    "moving_time_min": moving_s / 60,
                    # A split is one mile, so its pace is its moving time.
                    "pace_min_per_mi": moving_s / 60,
                    "avg_heartrate": mile_hr.mean() if len(mile_hr) else None,
                    "avg_power_w": mile_pw.mean() if len(mile_pw) else None,
                }
            )
            prev_t = t

    return pd.DataFrame(
        rows,
        columns=["workout_id", "mile", "moving_time_min", "pace_min_per_mi",
                 "avg_heartrate", "avg_power_w"],
    )
