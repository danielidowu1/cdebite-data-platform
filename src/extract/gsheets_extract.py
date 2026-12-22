"""Extract the four Google Sheets and save them as Parquet in the S3 raw layer."""
import io
import os
from datetime import datetime, timezone

import boto3
import gspread
import pandas as pd

# Settings from .env
AWS_REGION = os.environ["AWS_REGION"]
DATA_LAKE_BUCKET = os.environ["DATA_LAKE_BUCKET"]
GSHEET_KEY_FILE = os.environ["GSHEET_KEY_FILE"]
GSHEET_IDS = os.environ["GSHEET_IDS"].split(",")


def extract_sheet(spreadsheet):
    """Read the first tab into a DataFrame."""
    rows = spreadsheet.sheet1.get_all_values()
    column_names = rows[0]
    data = rows[1:]
    return pd.DataFrame(data, columns=column_names)


def add_metadata(df, sheet_name):
    """Tidy column names, drop blank rows and add tracking columns."""
    df.columns = df.columns.str.strip().str.lower()

    is_blank_row = (df == "").all(axis=1)
    df = df[~is_blank_row].copy()

    df["_source_file"] = sheet_name
    df["_source_system"] = "google_sheets"
    df["_loaded_at"] = datetime.now(timezone.utc).isoformat()
    return df


def load_to_s3(df, table_name):
    """Write the DataFrame to S3 as one Parquet file."""
    file = io.BytesIO()
    df.to_parquet(file, index=False)

    key = f"raw/google_sheets/{table_name}/load_date=full/data.parquet"
    s3 = boto3.client("s3", region_name=AWS_REGION)
    s3.put_object(Bucket=DATA_LAKE_BUCKET, Key=key, Body=file.getvalue())
    print(f"{table_name}: {len(df)} rows -> s3://{DATA_LAKE_BUCKET}/{key}")


def main():
    google = gspread.service_account(filename=GSHEET_KEY_FILE)

    for sheet_id in GSHEET_IDS:
        spreadsheet = google.open_by_key(sheet_id.strip())
        sheet_name = spreadsheet.title
        table_name = sheet_name.replace("restuarant", "restaurant")  # fix typo

        df = extract_sheet(spreadsheet)
        df = add_metadata(df, sheet_name)

        if df.empty:
            raise ValueError(f"{sheet_name} has no data")

        load_to_s3(df, table_name)


if __name__ == "__main__":
    main()