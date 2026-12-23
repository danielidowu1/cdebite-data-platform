# Start from the official Airflow image
FROM apache/airflow:3.4.1-python3.12

# Libraries for the extract and load scripts
COPY requirements.txt /tmp/requirements.txt
RUN python -m venv /home/airflow/pipeline-venv \
    && PIP_USER=false /home/airflow/pipeline-venv/bin/pip install --no-cache-dir -r /tmp/requirements.txt

# dbt in its own environment
RUN python -m venv /home/airflow/dbt-venv \
    && PIP_USER=false /home/airflow/dbt-venv/bin/pip install --no-cache-dir "dbt-core>=1.9,<2" "dbt-snowflake>=1.9,<2"

# Our code
COPY --chown=airflow:root src /opt/airflow/src
COPY --chown=airflow:root dbt /opt/airflow/dbt
COPY --chown=airflow:root dags /opt/airflow/dags