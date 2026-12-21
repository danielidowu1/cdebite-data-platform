import argparse
import io
import json
import os
from datetime import date, datetime, timedelta, timezone

import boto3
import pandas as pd

REGION = os.environ["AWS_REGION"]
SOURCE_BUCKET = os.environ["SOURCE_BUCKET"]
SOURCE_PREFIX = os.environ["SOURCE_PREFIX"]
BUCKET = os.environ["DATA_LAKE_BUCKET"]
ENTITIES = ["app_events", "driver_gps_pings"]

s3 = boto3.client("s3", region_name=REGION)


def partition(entity: str, day: date) -> str:
    return f"{entity}/year={day:%Y}/month={day:%m}/day={day:%d}/"


def list_parquet_keys(prefix: str) -> list[str]:
    keys = []
    for page in s3.get_paginator("list_objects_v2").paginate(Bucket=SOURCE_BUCKET, Prefix=prefix):
        keys += [o["Key"] for o in page.get("Contents", []) if o["Key"].endswith(".parquet")]
    return keys


def to_text(value):
    if isinstance(value, (dict, list)):
        return json.dumps(value, default=str)
    return value


def copy_day(entity: str, day: date) -> int:
    keys = list_parquet_keys(f"{SOURCE_PREFIX}/{partition(entity, day)}")
    if not keys:
        return 0
    frames = []
    for key in keys:
        body = s3.get_object(Bucket=SOURCE_BUCKET, Key=key)["Body"].read()
        df = pd.read_parquet(io.BytesIO(body))
        df.columns = [c.strip().lower() for c in df.columns]
        df["_source_file"] = key
        frames.append(df)
    df = pd.concat(frames, ignore_index=True)
    df = df.drop(columns=["year", "month", "day"], errors="ignore")
    df = df.map(to_text).astype("string")
    df["_source_system"] = "s3_events"
    df["_loaded_at"] = datetime.now(timezone.utc).isoformat()

    buf = io.BytesIO()
    df.to_parquet(buf, index=False)
    out_key = f"raw/s3_events/{partition(entity, day)}data.parquet"
    s3.put_object(Bucket=BUCKET, Key=out_key, Body=buf.getvalue())
    return len(df)


def all_days(entity: str) -> list[date]:
    days = set()
    for key in list_parquet_keys(f"{SOURCE_PREFIX}/{entity}/"):
        parts = dict(p.split("=") for p in key.split("/") if "=" in p)
        days.add(date(int(parts["year"]), int(parts["month"]), int(parts["day"])))
    return sorted(days)


def run(start: str | None, end: str | None, lookback: int) -> None:
    for entity in ENTITIES:
        if start:
            first = date.fromisoformat(start) - timedelta(days=lookback)
            last = date.fromisoformat(end)
            days = [first + timedelta(n) for n in range((last - first).days)]
        else:
            days = all_days(entity)
        for day in days:
            rows = copy_day(entity, day)
            print(f"{entity} {day}: {rows} rows")


if __name__ == "__main__":
    p = argparse.ArgumentParser(description="Copy S3 event partitions to the raw layer")
    p.add_argument("--start", help="first day, e.g. 2026-12-20 (omit for full load)")
    p.add_argument("--end", help="day after the last day, e.g. 2026-12-21")
    p.add_argument("--lookback", type=int, default=2, help="extra past days to re-copy for late data")
    a = p.parse_args()
    run(a.start, a.end, a.lookback)