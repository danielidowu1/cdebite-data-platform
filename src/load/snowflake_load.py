import os

import snowflake.connector

# Folder in the data lake for each table
TABLES = {
    "users": "supabase/users",
    "restaurants": "supabase/restaurants",
    "orders": "supabase/orders",
    "order_items": "supabase/order_items",
    "payments": "supabase/payments",
    "couriers": "supabase/couriers",
    "app_events": "s3_events/app_events",
    "driver_gps_pings": "s3_events/driver_gps_pings",
    "courier_shifts_incentives": "google_sheets/courier_shifts_incentives",
    "marketing_campaigns_promos": "google_sheets/marketing_campaigns_promos",
    "restaurant_commission_contracts": "google_sheets/restaurant_commission_contracts",
    "support_refunds_disputes": "google_sheets/support_refunds_disputes",
}


def connect():
    """Log in to Snowflake with the private key."""
    return snowflake.connector.connect(
        account=os.environ["SNOWFLAKE_ACCOUNT"],
        user=os.environ["SNOWFLAKE_USER"],
        private_key_file=os.environ["SNOWFLAKE_KEY_FILE"],
        authenticator="SNOWFLAKE_JWT",
        role="ACCOUNTADMIN",
        warehouse="CDEBITE_WH",
        database=os.environ.get("SNOWFLAKE_DATABASE", "CDEBITE"),
        schema="RAW",
    )


def create_table(cursor, table, folder):
    """Create the table, using the column names found in the Parquet files."""
    cursor.execute(f"""
        CREATE TABLE IF NOT EXISTS {table} USING TEMPLATE (
            SELECT ARRAY_AGG(OBJECT_CONSTRUCT(*))
            FROM TABLE(INFER_SCHEMA(
                LOCATION => '@DATA_LAKE_STAGE/{folder}/',
                FILE_FORMAT => 'PARQUET_FMT',
                IGNORE_CASE => TRUE
            ))
        )
    """)


def copy_files(cursor, table, folder):
    """Load only the files that are new or changed since the last run."""
    cursor.execute(f"""
        COPY INTO {table}
        FROM @DATA_LAKE_STAGE/{folder}/
        FILE_FORMAT = (FORMAT_NAME = 'PARQUET_FMT')
        MATCH_BY_COLUMN_NAME = CASE_INSENSITIVE
    """)


def count_rows(cursor, table):
    """Return how many rows the table has."""
    cursor.execute(f"SELECT COUNT(*) FROM {table}")
    return cursor.fetchone()[0]


def main():
    connection = connect()
    cursor = connection.cursor()

    for table, folder in TABLES.items():
        create_table(cursor, table, folder)
        copy_files(cursor, table, folder)
        print(f"{table}: {count_rows(cursor, table)} rows")

    connection.close()


if __name__ == "__main__":
    main()