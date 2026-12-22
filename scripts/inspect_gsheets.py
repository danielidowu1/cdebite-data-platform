import os

import gspread

gc = gspread.service_account(filename=os.environ["GSHEET_KEY_FILE"])
for sheet_id in os.environ["GSHEET_IDS"].split(","):
    book = gc.open_by_key(sheet_id.strip())
    print(f"\n=== {book.title}")
    for ws in book.worksheets():
        print(f"  tab '{ws.title}': {ws.row_count} rows | {ws.row_values(1)}")