import os
import smtplib
from datetime import datetime, timedelta
from email.message import EmailMessage

from airflow.providers.standard.operators.bash import BashOperator
from airflow.sdk import DAG

PYTHON = "/home/airflow/pipeline-venv/bin/python"
DBT = "/home/airflow/dbt-venv/bin/dbt"

# Each run processes the day before it runs
DATES = "--start {{ macros.ds_add(ds, -1) }} --end {{ ds }}"


def alert_on_failure(context):
    """Send an email when a task fails."""
    task = context["task_instance"]
    address = os.environ["ALERT_EMAIL"]

    email = EmailMessage()
    email["Subject"] = f"CDEBite pipeline failed: {task.task_id}"
    email["From"] = address
    email["To"] = address
    email.set_content(f"Task: {task.task_id}\nRun: {task.run_id}")

    with smtplib.SMTP_SSL("smtp.gmail.com", 465, timeout=30) as server:
        server.login(address, os.environ["ALERT_EMAIL_PASSWORD"])
        server.send_message(email)


default_args = {
    "retries": 2,
    "retry_delay": timedelta(minutes=5),
    "on_failure_callback": alert_on_failure,
}

with DAG(
    dag_id="cdebite_pipeline",
    schedule="0 5 * * *",
    start_date=datetime(2026, 10, 1),
    catchup=False,
    max_active_runs=1,
    default_args=default_args,
):
    extract_supabase = BashOperator(
        task_id="extract_supabase",
        bash_command=f"{PYTHON} src/extract/supabase_extract.py {DATES}",
        cwd="/opt/airflow",
    )

    extract_events = BashOperator(
        task_id="extract_events",
        bash_command=f"{PYTHON} src/extract/s3_events_extract.py {DATES}",
        cwd="/opt/airflow",
    )

    extract_gsheets = BashOperator(
        task_id="extract_gsheets",
        bash_command=f"{PYTHON} src/extract/gsheets_extract.py",
        cwd="/opt/airflow",
    )

    load_snowflake = BashOperator(
        task_id="load_snowflake",
        bash_command=f"{PYTHON} src/load/snowflake_load.py",
        cwd="/opt/airflow",
    )

    dbt_staging = BashOperator(
        task_id="dbt_staging",
        bash_command=f"{DBT} build --select staging",
        cwd="/opt/airflow/dbt",
    )

    dbt_marts = BashOperator(
        task_id="dbt_marts",
        bash_command=f"{DBT} build --select intermediate marts",
        cwd="/opt/airflow/dbt",
    )

    [extract_supabase, extract_events, extract_gsheets] >> load_snowflake
    load_snowflake >> dbt_staging >> dbt_marts