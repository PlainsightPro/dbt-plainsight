#!/usr/bin/env python3
"""Writes the expected values of the area history to seeds.

Reference implementation, independent of any database. The expected history
dimension and the expected as-of lookups are written down here by hand (from
docs/design.md, section 8); the version key is the standard key of the durable
key and the start of the version as text 'yyyy-mm-dd hh:mi:ss.ffffff':
  1. every part is turned into text and upper-cased,
  2. the parts are joined with '-',
  3. the text is hashed with SHA-256 (UTF-8 bytes),
  4. the first 14 hex characters are read as an integer.

Writes into seeds/history/:
  history__expected_dimension.csv   expected dimension_history result (without dbt_batch_id)
  history__fact_rows.csv            fact rows for the as-of lookups
  history__expected_lookups.csv     expected version key per fact row

usage: python scripts/expected_history_keys.py [output folder]
"""
import csv
import hashlib
import pathlib
import sys

FIRST = "1900-01-01 00:00:00.000000"


def moment(text):
    """Normalise a moment to the fixed form yyyy-mm-dd hh:mi:ss.ffffff."""
    if text is None:
        return None
    date, _, time = text.partition(" ")
    time = time or "00:00:00"
    if "." not in time:
        time += ".000000"
    head, _, frac = time.partition(".")
    return f"{date} {head}.{frac.ljust(6, '0')}"


def surrogate_key(parts):
    joined = "-".join(str(p).upper() for p in parts)
    return int(hashlib.sha256(joined.encode("utf-8")).hexdigest()[:14], 16)


def version_key(member, valid_from):
    return surrogate_key([member, valid_from])


# member: (label, phone, [(city, grade, valid_from, valid_to), ...]); the type 1
# columns (label, phone) are the member's latest values on every version.
MEMBERS = {
    # a single source version
    10: ("Member 10", "p10", [("Ghent", "A", FIRST, None)]),
    # a change only in an untracked column: merged into one version
    11: ("M11 new", "p11b", [("Ghent", "A", FIRST, None)]),
    # a change in a tracked column
    12: ("Member 12", "p12", [("Ghent", "A", FIRST, "2021-03-01 10:00:00"),
                              ("Bruges", "A", "2021-03-01 10:00:00", None)]),
    # a tracked column changes back; fractional seconds
    13: ("Member 13", "p13", [("Ghent", "A", FIRST, "2018-07-01 00:00:00"),
                              ("Bruges", "A", "2018-07-01 00:00:00", "2019-09-15 12:30:00.123456"),
                              ("Ghent", "A", "2019-09-15 12:30:00.123456", None)]),
    # missing to missing is no change
    14: ("Member 14", "p14b", [(None, "B", FIRST, None)]),
    # missing to a value and a value to missing are changes
    15: ("Member 15", "p15", [(None, "A", FIRST, "2016-01-01 00:00:00"),
                              ("Leuven", "A", "2016-01-01 00:00:00", "2017-01-01 00:00:00"),
                              (None, "A", "2017-01-01 00:00:00", None)]),
    # two tracked columns, only one changes (then an untracked change)
    16: ("Member 16", "p16b", [("Ghent", "A", FIRST, "2015-06-01 00:00:00"),
                               ("Ghent", "B", "2015-06-01 00:00:00", None)]),
    # closed by the source: the last version keeps its end, nothing is current
    17: ("Member 17", "p17", [("Ghent", "A", FIRST, "2021-05-05 12:00:00"),
                              ("Bruges", "A", "2021-05-05 12:00:00", "2022-06-01 08:30:00")]),
    # the latest value of a type 1 column is missing
    18: ("Member 18 new", None, [("Ghent", "A", FIRST, "2020-01-01 00:00:00"),
                                 ("Bruges", "A", "2020-01-01 00:00:00", None)]),
}

N, U = "N", "U"  # not applicable (-1), unknown (-2)

# fact_id, member code, date, moment, version start found by the date, by the moment
FACTS = [
    (1, 12, "2010-05-05", "2010-05-05 00:00:00", FIRST, FIRST),            # before the first source version
    (2, 13, "2019-01-01", "2019-01-01 13:00:00", "2018-07-01 00:00:00", "2018-07-01 00:00:00"),  # middle version
    (3, 12, "2021-03-01", "2021-03-01 10:00:00", FIRST, "2021-03-01 10:00:00"),  # moment equal to a start
    (4, 13, "2018-07-01", "2018-07-01 00:00:00", "2018-07-01 00:00:00", "2018-07-01 00:00:00"),  # equal to an end / next start
    (5, 13, "2019-09-15", "2019-09-15 12:30:00.123456", "2018-07-01 00:00:00", "2019-09-15 12:30:00.123456"),
    (6, 13, "2019-09-15", "2019-09-15 12:30:00.123455", "2018-07-01 00:00:00", "2018-07-01 00:00:00"),  # just before
    (7, 12, "2030-01-01", "2030-01-01 00:00:00", "2021-03-01 10:00:00", "2021-03-01 10:00:00"),  # after the last change
    (8, 12, None, None, "2021-03-01 10:00:00", "2021-03-01 10:00:00"),     # missing as-of: current version
    (9, 17, "2023-01-01", "2023-01-01 00:00:00", U, U),                     # closed member, after its end
    (10, 17, None, None, U, U),                                             # closed member, no current version
    (11, 99, "2020-01-01", "2020-01-01 00:00:00", U, U),                    # code that does not exist
    (12, None, "2020-01-01", "2020-01-01 00:00:00", N, N),                  # missing code
    (13, 17, "2022-01-01", "2022-01-01 00:00:00", "2021-05-05 12:00:00", "2021-05-05 12:00:00"),
    (14, 17, "2022-06-01", "2022-06-01 08:30:00", "2021-05-05 12:00:00", U),  # moment equal to the end of the last
    (15, 10, "2019-12-31", "2019-12-31 00:00:00", FIRST, FIRST),            # before the only source version
    (16, 11, "2020-06-01", "2020-06-01 00:00:00", FIRST, FIRST),            # merged member
    (17, 17, "2021-05-05", "2021-05-05 12:00:00", FIRST, "2021-05-05 12:00:00"),
]


def dimension_rows():
    rows = []
    for member, (label, phone, versions) in MEMBERS.items():
        for city, grade, start, end in versions:
            start, end = moment(start), moment(end)
            current = 1 if end is None else 0
            rows.append([version_key(member, start), member, start, end, current, label, city, grade, phone])
    for key, text in ((-1, "N/A"), (-2, "UNK")):
        rows.append([key, key, FIRST, None, 1, text, text, text, text])
    return rows


def lookup_key(member, start, special):
    if start == N:
        return -1
    if start == U:
        return -2
    return version_key(member, moment(start))


def write(path, header, rows):
    with open(path, "w", newline="", encoding="utf-8") as handle:
        writer = csv.writer(handle, lineterminator="\n")
        writer.writerow(header)
        writer.writerows(rows)
    print(f"wrote {len(rows)} rows to {path}")


def main():
    default = pathlib.Path(__file__).resolve().parent.parent / "seeds" / "history"
    out = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else default

    dim = dimension_rows()
    # version keys must be unique, and every looked-up version must exist
    assert len({r[0] for r in dim}) == len(dim)
    existing = {(r[1], r[2]) for r in dim}
    for _, member, _, _, by_date, by_moment in FACTS:
        for start in (by_date, by_moment):
            if start not in (N, U):
                assert (member, moment(start)) in existing, (member, start)

    write(out / "history__expected_dimension.csv",
          ["member_key", "member_durable_key", "valid_from", "valid_to", "is_current",
           "label", "city", "grade", "phone"], dim)
    write(out / "history__fact_rows.csv", ["fact_id", "member_id", "event_date", "event_moment"],
          [[f[0], f[1], f[2], f[3]] for f in FACTS])
    write(out / "history__expected_lookups.csv", ["fact_id", "expected_date_key", "expected_moment_key"],
          [[f[0], lookup_key(f[1], f[4], None), lookup_key(f[1], f[5], None)] for f in FACTS])


if __name__ == "__main__":
    main()
