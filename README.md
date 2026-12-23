# CDEBite Data Platform

A data platform for CDEBite, an on-demand food delivery company based in Lisbon, with restaurants and couriers in Lisbon, Porto, Braga and Coimbra. It collects data from three separate systems, cleans and tests it, and turns it into tables that answer business questions about profit, delivery delays and promotions.

## Contents

- [The problem](#the-problem)
- [Architecture](#architecture)
- [Data sources](#data-sources)
- [Tools and why they were chosen](#tools-and-why-they-were-chosen)
- [Project structure](#project-structure)
- [How the pipeline works](#how-the-pipeline-works)
- [Data model](#data-model)
- [Data quality](#data-quality)
- [Environments](#environments)
- [CI/CD](#cicd)
- [How to set up the project](#how-to-set-up-the-project)
- [Everyday commands](#everyday-commands)
- [What the data shows](#what-the-data-shows)
- [Assumptions](#assumptions)
- [Security](#security)
- [Known limits and next steps](#known-limits-and-next-steps)

## The problem

CDEBite's data is spread over a transactional database, event files in S3 and four manually maintained Google Sheets. Because these were never joined together, leadership could not answer four questions:

| Question | Where the answer now lives |
|---|---|
| How much profit does each order make? | `fct_orders.contribution_margin` |
| Why are deliveries late? | `fct_orders.is_late` and `fct_orders.delay_reason` |
| Which promo codes bring customers back, and where do users drop off in the app? | `mart_promo_performance` and `fct_sessions` |
| Can the numbers be trusted? | 39 automated dbt tests that run on every build |

## Architecture

```mermaid
flowchart LR
    subgraph Sources
        A[(Supabase PostgreSQL<br/>6 tables)]
        B[(AWS S3 Parquet<br/>app events, GPS pings)]
        C[Google Sheets<br/>4 trackers]
    end

    subgraph Lake[Data lake]
        D[(S3 bucket<br/>raw Parquet)]
    end

    subgraph DWH[Snowflake]
        E[RAW<br/>exact copies]
        F[STAGING<br/>cleaned views]
        G[MARTS<br/>facts and dimensions]
    end

    A -->|Python| D
    B -->|Python| D
    C -->|Python| D
    D -->|COPY INTO| E
    E -->|dbt| F
    F -->|dbt| G
    G --> H[Analysts, reports, ML]
```

- **Airflow** runs all of these steps every day for dev.
- **GitHub Actions** checks the code, publishes the Docker image, and deploys the warehouse to dev, stg and prod.
- **Terraform** creates the S3 buckets, the Snowflake objects and the Google service account.

## Data sources

| Source | Data | How it is read |
|---|---|---|
| Supabase (PostgreSQL) | `users`, `restaurants`, `orders`, `order_items`, `payments`, `couriers` | Login details come from AWS SSM Parameter Store at run time. Daily runs read only new or changed rows. |
| AWS S3 (Parquet) | `app_events`, `driver_gps_pings` | Files are split by year, month and day. Each run also re-reads the previous 2 days, to catch late files. |
| Google Sheets | Courier shifts and incentives, marketing campaigns and promos, restaurant commission contracts, support refunds and disputes | Read with a Google service account. These sheets are static, so each run reads them in full. |

First full load:

| Table | Rows | Table | Rows |
|---|---:|---|---:|
| `users` | 2,000 | `app_events` | 77,490 |
| `restaurants` | 120 | `driver_gps_pings` | 80,073 |
| `orders` | 15,500 | `courier_shifts_incentives` | 3,472 |
| `order_items` | 38,754 | `marketing_campaigns_promos` | 5 |
| `payments` | 17,327 | `restaurant_commission_contracts` | 240 |
| `couriers` | 150 | `support_refunds_disputes` | 662 |

## Tools and why they were chosen

| Tool | Used for | Why |
|---|---|---|
| Python and pandas | Extracting data | Simple to read, and enough for this data size. Spark would add complexity with no benefit here. |
| Amazon S3 and Parquet | Data lake | Cheap storage. Parquet is compressed and keeps column names. |
| Snowflake | Data warehouse | Storage and computing power scale separately. The warehouse pauses after 60 seconds without use, which saves cost. |
| dbt | Cleaning, modelling and testing | Transformations are plain SQL files in Git, with tests beside them. |
| Apache Airflow | Scheduling | Runs tasks in order, retries failures and sends alerts. |
| Docker | Packaging | The same image runs on any computer. |
| Terraform | Infrastructure as code | Infrastructure can be reviewed, repeated and rebuilt. |
| GitHub Actions | CI/CD | Lives next to the code, so every change is checked and deployed the same way. |

## Project structure

```text
cdebite-data-platform/
├── .github/workflows/
│   ├── ci-cd.yml                 # Checks code, then builds and pushes the Docker image
│   ├── deploy.yml                # Deploys to dev, then stg, then prod
│   └── deploy_environment.yml    # The steps used to deploy one environment
├── dags/
│   └── cdebite_pipeline.py       # The daily Airflow pipeline
├── dbt/
│   ├── macros/                   # Small reusable pieces of SQL
│   ├── models/
│   │   ├── staging/              # 12 cleaning models, one per raw table
│   │   ├── intermediate/         # Courier cost per order
│   │   └── marts/                # Facts, dimensions and the promo summary
│   ├── dbt_project.yml
│   ├── profiles.yml              # Snowflake login, read from settings
│   └── requirements.txt          # dbt version used by the deploy
├── scripts/                      # Helper scripts for looking at the data
├── src/
│   ├── extract/                  # One script per source
│   │   ├── supabase_extract.py
│   │   ├── s3_events_extract.py
│   │   └── gsheets_extract.py
│   └── load/
│       └── snowflake_load.py     # Copies the raw files into Snowflake
├── terraform/
│   ├── bootstrap/                # Creates the bucket that holds Terraform's state
│   ├── envs/dev/                 # Data lake, Snowflake warehouse, dev database, Google service account
│   └── warehouse/                # stg and prod databases, chosen with ENV
├── .env.example                  # The settings you need, without values
├── docker-compose.yml            # Airflow and its own database
├── Dockerfile
├── Makefile                      # Short commands for everyday work
└── requirements.txt
```

## How the pipeline works

The Airflow DAG `cdebite_pipeline` runs every day at 05:00 UTC and processes the previous day.

```mermaid
flowchart LR
    A[extract_supabase] --> D[load_snowflake]
    B[extract_events] --> D
    C[extract_gsheets] --> D
    D --> E[dbt_staging]
    E --> F[dbt_marts]
```

1. **Extract.** Three tasks run side by side and write Parquet files to the `raw/` folder in S3. Column names are tidied and values are kept as text. Each row also gets `_source_system` and `_loaded_at`, so its origin and load time are always known.
2. **Load.** `COPY INTO` copies new or changed files into the Snowflake `RAW` schema. Snowflake remembers which files it has already loaded.
3. **Clean.** dbt builds and tests the `STAGING` views.
4. **Model.** dbt builds and tests the `MARTS` tables. If a staging test fails, this step does not run.

| Good practice | How it is done |
|---|---|
| **Idempotency** (safe to run again) | Extracting the same day again overwrites the same file. If a changed file is loaded twice, staging keeps only the newest copy of each row. |
| **Incremental processing** | Daily runs extract only recent data, load only new files, and `fct_app_events` adds only recent events. |
| **Late data** | The last 2 days of event files are read again on every run. |
| **Retries** | Each task is retried 2 times, 5 minutes apart. |
| **Failure alerts** | An email names the task that failed. |
| **No overlapping runs** | Only one run is allowed at a time. |

## Data model

The data moves through three Snowflake schemas: `RAW` (as received), `STAGING` (cleaned) and `MARTS` (ready to use). The marts follow a **star schema**: fact tables hold what happened, and dimension tables describe who, what, where and when.

**Facts**

| Table | One row per | Use it for |
|---|---|---|
| `fct_orders` | Order | Profit, delivery times, late orders and their reason |
| `fct_order_items` | Item in an order | What customers buy |
| `fct_delivery_tracking` | Order and courier | A summary of the courier's GPS pings |
| `fct_app_events` | App event | Detailed app activity |
| `fct_sessions` | App session | Which steps from opening the app to ordering were reached |

**Dimensions:** `dim_users`, `dim_restaurants`, `dim_couriers`, `dim_promotions`, `dim_date`

**Summary:** `mart_promo_performance` has one row per promo code, with its cost, average margin and how often customers ordered again.

**How profit per order is calculated**

```text
contribution margin = commission + delivery fee - discount - courier cost - approved refunds
```

- **Commission** uses the contract rate that was valid on the order's date, because rates changed during October.
- **Courier cost** is the delivery time multiplied by the courier's hourly rate, plus the bonus at peak hours.

**How the delay reason is chosen:** an order is late if it takes more than 60 minutes. Its preparation time is compared with the restaurant's normal preparation time, and its transit time with the average transit time. The stage that ran further over is given as the reason.

## Data quality

| Problem found in the data | What was done |
|---|---|
| Promo codes in mixed case (`VIP25` and `vip25`) | Spaces removed and changed to capitals |
| Untidy emails, cities and statuses | Spaces removed and letter case made consistent |
| 2,925 failed payments and 1,827 second attempts | Only successful payments count as money received |
| Two commission contracts per restaurant | Each order is matched to the contract valid on its date |
| Sheet times written as `9:00` instead of `09:00`, with no time zone | Format corrected and times treated as UTC |
| Repeated rows after a reload | Only the newest copy of each row is kept |

dbt runs **39 tests**. They check that IDs are unique and not empty, and that orders link to real customers, restaurants, couriers and promo codes. A full build of the 24 models and 39 tests finishes with `PASS=63 ERROR=0`.

## Environments

| | dev | stg | prod |
|---|---|---|---|
| **Purpose** | Build and try changes | Final check before release | The version the business uses |
| **Snowflake database** | `CDEBITE` | `CDEBITE_STG` | `CDEBITE_PROD` |
| **Terraform folder** | `terraform/envs/dev` | `terraform/warehouse` | `terraform/warehouse` |
| **Terraform state** | Its own file | Its own file | Its own file |
| **Data is refreshed by** | Airflow every day, and each deploy | Each deploy | Each deploy |

The setting `SNOWFLAKE_DATABASE` chooses the environment, so the same code runs in all three. They share one S3 bucket of raw files and one Snowflake warehouse, but each has its own database and tables.

`STAGING` and stg are different things: `STAGING` is the schema where data is cleaned, and stg is the test environment.

## CI/CD

**`ci-cd.yml` checks and packages the code**

- On every pull request and every push to `main`, it checks the Python code with `ruff` and the Terraform formatting.
- On `main` only, it then builds the Docker image and pushes it to Docker Hub as `cdebite-pipeline`, tagged `latest` and with the commit ID.

**`deploy.yml` releases the warehouse on every push to `main`**

```mermaid
flowchart LR
    A[check] --> B[dev] --> C[stg] --> D[prod]
```

Each environment loads the raw files, then builds and tests the dbt models. If one fails, the next ones do not start, so an error found in stg never reaches prod. The first full deploy passed in all three environments in 5 minutes 6 seconds.

## How to set up the project

These steps are for Linux, or Ubuntu on Windows (WSL).

### 1. What you need first

- Python 3, Git, `make`, OpenSSL, Terraform 1.10 or later, Docker with Compose, the AWS CLI and the Google Cloud CLI
- An AWS account with access to S3 and SSM, a Snowflake account, and a Google Cloud project
- Your own copies of the four Google Sheets

### 2. Get the code and create your settings files

```bash
git clone https://github.com/danielidowu1/cdebite-data-platform.git
cd cdebite-data-platform
cp .env.example .env
aws configure
gcloud auth application-default login
```

Fill in `.env` with your own values, and use `eu-central-1` as the AWS region. Then create `terraform/envs/dev/terraform.tfvars` with these four values:

```hcl
snowflake_organization = "YOUR_ORGANIZATION"
snowflake_account      = "YOUR_ACCOUNT"
aws_access_key_id      = "YOUR_AWS_KEY_ID"
aws_secret_access_key  = "YOUR_AWS_SECRET_KEY"
```

Git ignores both files, so your values stay on your computer.

| Settings in `.env` | What they are |
|---|---|
| `AWS_REGION`, `DATA_LAKE_BUCKET` | Your AWS region and raw data bucket |
| `SUPABASE_SSM_PARAM`, `SUPABASE_SCHEMA` | Where the database login is stored, and the schema to read |
| `SOURCE_BUCKET`, `SOURCE_PREFIX` | Where the event and GPS files are |
| `GSHEET_KEY_FILE`, `GSHEET_IDS` | The Google key file, and the IDs of your four sheets |
| `SNOWFLAKE_ACCOUNT`, `SNOWFLAKE_USER`, `SNOWFLAKE_KEY_FILE` | The Snowflake login |
| `ALERT_EMAIL`, `ALERT_EMAIL_PASSWORD` | The Gmail address for alerts, and its app password |
| `AIRFLOW_DB_USER`, `AIRFLOW_DB_PASSWORD` | A login you choose for Airflow's own database |

### 3. Create the Snowflake user

Terraform needs a login before it can create anything, so this step is done once by hand. First create a key pair:

```bash
mkdir -p ~/.snowflake
openssl genrsa 2048 | openssl pkcs8 -topk8 -inform PEM -out ~/.snowflake/terraform_key.p8 -nocrypt
openssl rsa -in ~/.snowflake/terraform_key.p8 -pubout -out ~/.snowflake/terraform_key.pub
chmod 600 ~/.snowflake/terraform_key.p8
grep -v "PUBLIC KEY" ~/.snowflake/terraform_key.pub | tr -d '\n'; echo
```

Then run this in a Snowflake worksheet, with the line printed above in place of `PASTE_KEY_HERE`:

```sql
USE ROLE ACCOUNTADMIN;
CREATE USER IF NOT EXISTS TERRAFORM_SVC
  TYPE = SERVICE
  RSA_PUBLIC_KEY = 'PASTE_KEY_HERE'
  DEFAULT_ROLE = ACCOUNTADMIN;
GRANT ROLE ACCOUNTADMIN TO USER TERRAFORM_SVC;
```

### 4. Create the infrastructure

S3 bucket names must be unique across all of AWS. In your own account, change the bucket names in the Terraform files first, including the state bucket in each `backend.tf`. Set your own Google Cloud project ID in `terraform/envs/dev/google.tf` too.

```bash
# The bucket that stores Terraform's state (once only)
terraform -chdir=terraform/bootstrap init
terraform -chdir=terraform/bootstrap apply -var="bucket_name=YOUR_STATE_BUCKET"

# The dev environment
make infra

# The stg and prod databases
cp terraform/envs/dev/terraform.tfvars terraform/warehouse/
make tf-apply ENV=stg
make tf-apply ENV=prod
```

Read each plan before typing `yes`.

### 5. Give the pipeline access to the Google Sheets

`make infra` prints the service account's email as `extractor_email`. Share your four sheets with that address as **Viewer**, then create its key outside the project folder:

```bash
mkdir -p ~/.gcp
gcloud iam service-accounts keys create ~/.gcp/cdebite-sa.json --iam-account=EXTRACTOR_EMAIL
chmod 600 ~/.gcp/cdebite-sa.json
```

Put the full path of this file in `.env` as `GSHEET_KEY_FILE`.

### 6. Install the Python libraries and dbt

dbt has its own environment, so its libraries cannot clash with those of the other scripts.

```bash
make setup
.venv/bin/pip install uv
.venv/bin/uv venv --python 3.12 .venv-dbt
.venv/bin/uv pip install --python .venv-dbt/bin/python -r dbt/requirements.txt
make dbt-debug
```

`make dbt-debug` should end with `All checks passed!`.

### 7. Run the first full load

```bash
make extract-supabase
make extract-events
make extract-gsheets
make load-snowflake
make dbt-build
```

The last command should end with `ERROR=0`.

### 8. Start Airflow

```bash
docker build -t cdebite-pipeline:dev .
docker compose up -d
```

Open http://localhost:8080 and switch on `cdebite_pipeline`. The page is only reachable from your own computer.

### 9. Turn on the automatic deploy

Add these secrets in GitHub under **Settings → Secrets and variables → Actions**:

- `SNOWFLAKE_ACCOUNT`
- `SNOWFLAKE_USER_DEV`, `SNOWFLAKE_USER_STG`, `SNOWFLAKE_USER_PROD`
- `SNOWFLAKE_PRIVATE_KEY_DEV`, `SNOWFLAKE_PRIVATE_KEY_STG`, `SNOWFLAKE_PRIVATE_KEY_PROD`
- `DOCKERHUB_USERNAME`, `DOCKERHUB_TOKEN` (a Docker Hub access token with Read & Write permission)

Every push to `main` then publishes the Docker image and deploys to dev, stg and prod.

## Everyday commands

| Command | What it does |
|---|---|
| `make extract-supabase START=2026-10-01 END=2026-10-02` | Extracts one day. `extract-events` accepts the same dates. Without dates, it extracts everything. |
| `make load-snowflake` | Loads new raw files into Snowflake |
| `make dbt-build` | Builds and tests all dbt models |
| `SNOWFLAKE_DATABASE=CDEBITE_STG make dbt-build` | Does the same in stg |
| `make tf-plan ENV=prod` | Shows what Terraform would change in prod, without changing it |
| `docker compose logs airflow --tail 40` | Shows the latest Airflow messages |

After changing anything in `src/` or `dbt/`, build the Docker image again so Airflow uses the new code.

## What the data shows

These results use October 2026 data.

**Profit.** CDEBite makes an average of **€9.71 per delivered order**, or about €120,000 over 12,402 delivered orders.

| Average per delivered order | € |
|---|---:|
| Commission | 14.90 |
| Delivery fee | + 3.49 |
| Discount | - 1.68 |
| Courier cost | - 6.27 |
| Approved refunds | - 0.73 |
| **Contribution margin** | **9.71** |

**Delays.** The average delivery takes 47.9 minutes, and **15.5% are late** (1,928 orders).

- **85% of late orders are slow in courier transit** (1,637), and 15% in the restaurant (291).
- Peak hours and recorded shift coverage make little difference. The late rate stays between 13.9% and 16.6%.

**Shift records.** Only 19% of picked-up orders (2,500 of 13,221) fall inside a recorded courier shift.

**App funnel.** The number of events is almost the same at every step, from opening the app (15,495) to placing an order (15,500). This dataset therefore does not show where users drop off.

**Recommendations**

1. Look at courier routes, distances and order assignment first. That is where most late orders lose time.
2. Check why most pickups fall outside recorded shifts. Either the shift sheet is incomplete, or couriers work unplanned hours.
3. Check that the app also records sessions that end without an order. Without them, the funnel cannot be improved.

## Assumptions

- A delivery is late after 60 minutes. The business gave no official target.
- Peak hours are 12:00-13:59 and 19:00-21:59, Lisbon time.
- CDEBite pays for the promo discounts, not the restaurants.
- Courier cost covers delivery time only, not paid waiting time. If an order has no recorded shift, the courier's average hourly rate is used.
- Times in the Google Sheets are in UTC.

## Security

- Passwords and keys are never written in the code. They are kept in `.env`, `terraform.tfvars`, AWS SSM and GitHub secrets.
- `.env.example` lists the setting names only.
- Key files stay outside the project folder. Docker reads them as read-only files, and they are not part of the image.
- Snowflake logins use a key pair instead of a password.

## Known limits and next steps

| Today | Next step |
|---|---|
| All three environments use the same Snowflake admin login | Give each its own user that can only reach its own database |
| Airflow refreshes dev every day, while stg and prod are refreshed only by a deploy | Run the daily pipeline for prod too, on a server that is always on |
| Prod is deployed as soon as stg passes | Ask for a person's approval before prod |
| One raw data bucket is shared by all environments | Give each its own bucket and AWS account |
| Snowflake reads S3 with an AWS access key, because the shared AWS account does not allow creating IAM roles | Use a Snowflake storage integration with an IAM role |
| pandas holds each batch in memory | For much larger data, load event files straight into Snowflake |
| Most marts are rebuilt in full | Make `fct_orders` and the GPS summary incremental |
