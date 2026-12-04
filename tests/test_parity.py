"""The parity check is what tells us the dbt port is right, so it needs to be
right itself: a comparer that reports MATCH on different data is worse than
none. Synthetic frames only (this repo is public)."""

import numpy as np
import pandas as pd

from pipeline.parity import compare


def test_identical_frames_match():
    df = pd.DataFrame({"k": [1, 2], "x": [1.5, np.nan], "s": ["a", None]})
    r = compare(df, df.copy(), ["k"])
    assert not len(r["only_old"]) and not len(r["only_new"]) and not r["mismatches"]


def test_float_noise_is_not_a_difference():
    old = pd.DataFrame({"k": [1], "x": [0.1 + 0.2]})
    new = pd.DataFrame({"k": [1], "x": [0.3]})
    assert not compare(old, new, ["k"])["mismatches"]


def test_a_real_value_change_is_reported():
    old = pd.DataFrame({"k": [1, 2], "x": [10.0, 20.0]})
    new = pd.DataFrame({"k": [1, 2], "x": [10.0, 20.5]})
    r = compare(old, new, ["k"])
    assert list(r["mismatches"]) == ["x"]
    assert r["mismatches"]["x"]["k"].tolist() == [2]


def test_null_on_one_side_only_is_a_difference():
    old = pd.DataFrame({"k": [1], "x": [np.nan]})
    new = pd.DataFrame({"k": [1], "x": [5.0]})
    assert "x" in compare(old, new, ["k"])["mismatches"]


def test_missing_and_extra_rows_are_reported_by_key():
    old = pd.DataFrame({"k": [1, 2], "x": [1.0, 2.0]})
    new = pd.DataFrame({"k": [2, 3], "x": [2.0, 3.0]})
    r = compare(old, new, ["k"])
    assert r["only_old"]["k"].tolist() == [1]
    assert r["only_new"]["k"].tolist() == [3]


def test_surrogate_keys_are_not_compared():
    old = pd.DataFrame({"k": [1], "gear_key": [1]})
    new = pd.DataFrame({"k": [1], "gear_key": [7]})
    assert not compare(old, new, ["k"])["mismatches"]
