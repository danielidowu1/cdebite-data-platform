.RECIPEPREFIX = >
SHELL := /bin/bash
ifneq (,$(wildcard .env))
include .env
export
endif

.PHONY: setup infra extract-supabase

setup:
> python3 -m venv .venv
> .venv/bin/pip install --upgrade pip
> .venv/bin/pip install -r requirements.txt

infra:
> cd terraform/envs/dev && terraform init && terraform apply

extract-supabase:
> .venv/bin/python src/extract/supabase_extract.py $(if $(START),--start $(START) --end $(END))

extract-events:
> .venv/bin/python src/extract/s3_events_extract.py $(if $(START),--start $(START) --end $(END))

inspect-gsheets:
> .venv/bin/python scripts/inspect_gsheets.py

extract-gsheets:
> .venv/bin/python src/extract/gsheets_extract.py

load-snowflake:
> .venv/bin/python src/load/snowflake_load.py