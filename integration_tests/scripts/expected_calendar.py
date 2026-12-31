#!/usr/bin/env python3
"""Writes the expected rows of the calendar macro to seeds.

Reference implementation of the calendar, independent of any database: it uses
only the standard library (datetime, isocalendar). Every case below becomes one
seed `calendar__expected_<case>.csv`; the file seeds/calendar/_calendar_seeds.yml
holds the column types of all of them. Dates are written as text 'YYYY-MM-DD',
yes/no columns as 1 or 0. dbt_batch_id is not part of the seeds (it is checked
separately).

The cases must match the models in models/calendar/ (calendar__c1_base, ...).

usage: python scripts/expected_calendar.py [output_directory]
default output: seeds/calendar
"""
import csv
import datetime
import pathlib
import sys

NAMES = {
    "en": {
        "months": ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"],
        "months_short": ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"],
        "weekdays": ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"],
        "weekdays_short": ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"],
    },
    "nl": {
        "months": ["januari", "februari", "maart", "april", "mei", "juni", "juli", "augustus", "september", "oktober", "november", "december"],
        "months_short": ["jan", "feb", "mrt", "apr", "mei", "jun", "jul", "aug", "sep", "okt", "nov", "dec"],
        "weekdays": ["maandag", "dinsdag", "woensdag", "donderdag", "vrijdag", "zaterdag", "zondag"],
        "weekdays_short": ["ma", "di", "wo", "do", "vr", "za", "zo"],
    },
    "fr": {
        "months": ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"],
        "months_short": ["janv.", "févr.", "mars", "avr.", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."],
        "weekdays": ["lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"],
        "weekdays_short": ["lun.", "mar.", "mer.", "jeu.", "ven.", "sam.", "dim."],
    },
    "de": {
        "months": ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"],
        "months_short": ["Jan", "Feb", "Mär", "Apr", "Mai", "Jun", "Jul", "Aug", "Sep", "Okt", "Nov", "Dez"],
        "weekdays": ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"],
        "weekdays_short": ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"],
    },
}

START = "2019-12-23"
END = "2021-01-10"

# case name -> arguments of the macro (what the model passes)
CASES = {
    "c1_base": dict(start=START, end=END),
    "c2_full": dict(start=START, end=END, languages=["en", "nl", "fr", "de"],
                    fiscal_month=7, label="end", relative=True, today="2020-06-15"),
    "c3_fiscal_start": dict(start=START, end=END, fiscal_month=4, label="start"),
    "c4_fiscal_one": dict(start=START, end=END, fiscal_month=1, label="end"),
    "c5_outside": dict(start=START, end=END, relative=True, today="2030-01-01"),
    "c6_single": dict(start="2020-12-31", end="2020-12-31"),
}

BASE = [
    ("date_key", "int"), ("calendar_date", "date"), ("calendar_year", "int"),
    ("semester_number", "int"), ("quarter_number", "int"), ("quarter_name", "text:2"),
    ("year_quarter", "text:7"), ("month_number", "int"), ("month_name", "text:20"),
    ("month_name_short", "text:10"), ("year_month", "text:7"), ("year_month_number", "int"),
    ("day_of_month", "int"), ("day_of_year", "int"), ("weekday_number", "int"),
    ("weekday_name", "text:20"), ("weekday_name_short", "text:10"), ("iso_week_number", "int"),
    ("iso_year", "int"), ("iso_year_week", "text:8"), ("first_day_of_week", "date"),
    ("first_day_of_month", "date"), ("last_day_of_month", "date"), ("is_weekend", "bool"),
]
UNITS = ["day", "week", "month", "quarter", "year"]


def parse(text):
    return datetime.date.fromisoformat(text)


def columns(case):
    cols = list(BASE)
    for lang in case.get("languages", []):
        cols += [(f"month_name_{lang}", "text:20"), (f"month_name_short_{lang}", "text:10"),
                 (f"weekday_name_{lang}", "text:20"), (f"weekday_name_short_{lang}", "text:10")]
    if case.get("fiscal_month"):
        cols += [("fiscal_year", "int"), ("fiscal_quarter_number", "int"), ("fiscal_month_number", "int")]
    if case.get("relative"):
        cols += [(f"relative_{u}", "int") for u in UNITS]
        cols += [(f"is_current_{u}", "bool") for u in UNITS]
    return cols


def last_day_of_month(d):
    first_next = datetime.date(d.year + 1, 1, 1) if d.month == 12 else datetime.date(d.year, d.month + 1, 1)
    return first_next - datetime.timedelta(days=1)


def quarter(month):
    return (month - 1) // 3 + 1


def fiscal_values(d, m, label):
    """Fiscal year of a day when the fiscal year starts in month m."""
    start_year = d.year if d.month >= m else d.year - 1
    end_year = start_year if m == 1 else start_year + 1
    month_number = (d.month - m) % 12 + 1
    return (end_year if label == "end" else start_year), quarter(month_number), month_number


def monday(d):
    return d - datetime.timedelta(days=d.isoweekday() - 1)


def row(case, d):
    iso_year, iso_week, iso_weekday = d.isocalendar()
    q = quarter(d.month)
    values = {
        "date_key": d.year * 10000 + d.month * 100 + d.day,
        "calendar_date": d.isoformat(),
        "calendar_year": d.year,
        "semester_number": 1 if d.month <= 6 else 2,
        "quarter_number": q,
        "quarter_name": f"Q{q}",
        "year_quarter": f"{d.year}-Q{q}",
        "month_number": d.month,
        "month_name": NAMES["en"]["months"][d.month - 1],
        "month_name_short": NAMES["en"]["months_short"][d.month - 1],
        "year_month": f"{d.year}-{d.month:02d}",
        "year_month_number": d.year * 100 + d.month,
        "day_of_month": d.day,
        "day_of_year": d.timetuple().tm_yday,
        "weekday_number": iso_weekday,
        "weekday_name": NAMES["en"]["weekdays"][iso_weekday - 1],
        "weekday_name_short": NAMES["en"]["weekdays_short"][iso_weekday - 1],
        "iso_week_number": iso_week,
        "iso_year": iso_year,
        "iso_year_week": f"{iso_year}-W{iso_week:02d}",
        "first_day_of_week": monday(d).isoformat(),
        "first_day_of_month": d.replace(day=1).isoformat(),
        "last_day_of_month": last_day_of_month(d).isoformat(),
        "is_weekend": 1 if iso_weekday >= 6 else 0,
    }
    for lang in case.get("languages", []):
        values[f"month_name_{lang}"] = NAMES[lang]["months"][d.month - 1]
        values[f"month_name_short_{lang}"] = NAMES[lang]["months_short"][d.month - 1]
        values[f"weekday_name_{lang}"] = NAMES[lang]["weekdays"][iso_weekday - 1]
        values[f"weekday_name_short_{lang}"] = NAMES[lang]["weekdays_short"][iso_weekday - 1]
    if case.get("fiscal_month"):
        year, fq, fm = fiscal_values(d, case["fiscal_month"], case["label"])
        values.update(fiscal_year=year, fiscal_quarter_number=fq, fiscal_month_number=fm)
    if case.get("relative"):
        t = parse(case["today"])
        rel = {
            "day": (d - t).days,
            "week": (monday(d) - monday(t)).days // 7,
            "month": (d.year - t.year) * 12 + d.month - t.month,
            "quarter": (d.year - t.year) * 4 + quarter(d.month) - quarter(t.month),
            "year": d.year - t.year,
        }
        for unit in UNITS:
            values[f"relative_{unit}"] = rel[unit]
            values[f"is_current_{unit}"] = 1 if rel[unit] == 0 else 0
    return values


def yaml_type(kind):
    if kind in ("int", "bool"):
        return "int"
    if kind == "date":
        return "varchar(10)"
    return f"varchar({kind.split(':')[1]})"


def main():
    default = pathlib.Path(__file__).resolve().parent.parent / "seeds" / "calendar"
    out = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else default
    out.mkdir(parents=True, exist_ok=True)
    yaml = ["version: 2", "", "seeds:"]
    for name, case in CASES.items():
        cols = columns(case)
        start, end = parse(case["start"]), parse(case["end"])
        days = [start + datetime.timedelta(days=i) for i in range((end - start).days + 1)]
        with open(out / f"calendar__expected_{name}.csv", "w", newline="", encoding="utf-8") as handle:
            writer = csv.writer(handle, lineterminator="\n")
            writer.writerow([c for c, _ in cols])
            for d in days:
                values = row(case, d)
                writer.writerow([values[c] for c, _ in cols])
        yaml += [f"  - name: calendar__expected_{name}",
                 "    description: Expected calendar rows, written by scripts/expected_calendar.py.",
                 "    config:", "      column_types:"]
        yaml += [f"        {c}: {yaml_type(k)}" for c, k in cols]
        print(f"wrote {len(days)} rows for {name}")
    (out / "_calendar_seeds.yml").write_text("\n".join(yaml) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
