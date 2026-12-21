import json
import boto3
import psycopg

ssm = boto3.client("ssm", region_name="eu-central-1")
raw = ssm.get_parameter(
    Name="/production/supabase/database/credentials", WithDecryption=True
)["Parameter"]["Value"]
creds = json.loads(raw)

with psycopg.connect(
    host=creds["host"],
    port=5432,
    dbname=creds["database_name"],
    user=creds["username"],
    password=creds["password"],
    sslmode="require",
    connect_timeout=15,
) as conn:
    rows = conn.execute(
        "select table_schema, table_name from information_schema.tables "
        "where table_schema not in ('pg_catalog','information_schema') "
        "order by 1, 2"
    ).fetchall()
    for schema, table in rows:
        print(f"{schema}.{table}")