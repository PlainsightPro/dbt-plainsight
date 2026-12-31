#!/usr/bin/env python3
"""Writes the expected values of surrogate_key_bigint to a seed.

Reference implementation of the key, independent of any database:
  1. every part is turned into text and upper-cased,
  2. a missing part (None) becomes '_surrogate_key_null_',
  3. two or more parts are joined with '-',
  4. the text is hashed with SHA-256 (UTF-8 bytes),
  5. the first 14 hex characters are read as an integer.

The case names must match those in models/foundation/foundation__keys.sql.

usage: python scripts/expected_keys.py [output.csv]
default output: seeds/foundation/foundation__expected_keys.csv
"""
import csv
import hashlib
import pathlib
import sys

NULL_TEXT = "_surrogate_key_null_"


def surrogate_key(parts):
    texts = [NULL_TEXT if p is None else str(p).upper() for p in parts]
    joined = "-".join(texts)
    return int(hashlib.sha256(joined.encode("utf-8")).hexdigest()[:14], 16)


CASES = {
    "lower_abc": ["abc"],
    "upper_abc": ["ABC"],
    "hyphen_inside": ["a-b"],
    "parts_ab_c": ["ab", "c"],
    "parts_a_bc": ["a", "bc"],
    "missing_and_a": [None, "a"],
    "missing_only": [None],
    "empty_text_only": [""],
    "empty_text_and_a": ["", "a"],
    "unicode_text": ["Ünïcödé €"],
    "long_text_300": ["abcdefghij" * 30],
    "integer_123": [123],
}


def main():
    default = pathlib.Path(__file__).resolve().parent.parent / "seeds" / "foundation" / "foundation__expected_keys.csv"
    out = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else default
    rows = {name: surrogate_key(parts) for name, parts in CASES.items()}

    # The cases the tests rely on to be different must differ.
    assert rows["lower_abc"] == rows["upper_abc"]
    assert rows["parts_ab_c"] != rows["parts_a_bc"]
    assert rows["missing_only"] != rows["empty_text_only"]
    assert rows["missing_and_a"] != rows["empty_text_and_a"]
    assert len(CASES["long_text_300"][0]) == 300

    with open(out, "w", newline="", encoding="utf-8") as handle:
        writer = csv.writer(handle, lineterminator="\n")
        writer.writerow(["case_name", "expected"])
        for name, value in rows.items():
            writer.writerow([name, value])
    print(f"wrote {len(rows)} rows to {out}")


if __name__ == "__main__":
    main()
