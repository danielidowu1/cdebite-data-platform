import io
import json
import os
import sys
from datetime import datetime, timezone

import boto3
import pandas as pd
import psycopg

REGION = os.environ["AWS_REGION"]
SSM_PARAM = os.environ["SUPABASE_SSM_PARAM"]
SCHEMA = os.environ["SUPABASE_SCHEMA"]
BUCKET = os.environ["DATA_LAKE_BUCKET"]

# table -> column used to pick up new/changed rows (incremental load)
TABLES = {
    "users": "updated_at",
    "restaurants": "updated_at",
    "orders": "updated_at",
    "payments": "updated_at",
    "order_items": "created_at",
    "couriers": "created_at",
}


def get_credentials() -> dict:
    ssm = boto3.client("ssm", region_name=REGION)
    value = ssm.get_parameter(Name=SSM_PARAM, WithDecryption=True)["Parameter"]["Value"]
    return json.loads(value)


def extract_table(conn, table: str, start: str | None, end: str | None) -> pd.DataFrame:
    col = TABLES[table]
    if start is None:
        cur = conn.execute(f'select * from {SCHEMA}."{table}"')
    else:
        sql = f'select * from {SCHEMA}."{table}" where {col} >= %s and {col} < %s'
        cur = conn.execute(sql, (start, end))
    columns = [d.name.strip().lower() for d in cur.description]
    df = pd.DataFrame(cur.fetchall(), columns=columns).astype("string")
    df["_source_system"] = "supabase"
    df["_source_table"] = table
    df["_loaded_at"] = datetime.now(timezone.utc).isoformat()
    return df


def write_parquet(df: pd.DataFrame, table: str, start: str | None) -> str:
    load_date = start[:10] if start else "full"
    key = f"raw/supabase/{table}/load_date={load_date}/{table}.parquet"
    buf = io.BytesIO()
    df.to_parquet(buf, index=False)
    boto3.client("s3", region_name=REGION).put_object(Bucket=BUCKET, Key=key, Body=buf.getvalue())
    return key


def run(start: str | None, end: str | None) -> None:
    c = get_credentials()
    with psycopg.connect(
        host=c["host"], port=5432, dbname=c["database_name"],
        user=c["username"], password=c["password"],
        sslmode="require", connect_timeout=15,
    ) as conn:
        for table in TABLES:
            df = extract_table(conn, table, start, end)
            key = write_parquet(df, table, start)
            print(f"{table}: {len(df)} rows -> s3://{BUCKET}/{key}")


if __name__ == "__main__":
    if len(sys.argv) == 3:
        run(sys.argv[1], sys.argv[2])  # incremental: given window
    else:
        run(None, None)  # full load: everything