locals {
  database_name    = "CDEBITE_${upper(var.environment)}"
  data_lake_bucket = "cdebite-datalake-idowu-dev"
}

provider "snowflake" {
  organization_name        = var.snowflake_organization
  account_name             = var.snowflake_account
  user                     = var.snowflake_user
  role                     = "ACCOUNTADMIN"
  authenticator            = "SNOWFLAKE_JWT"
  private_key              = file(pathexpand(var.snowflake_private_key_path))
  preview_features_enabled = ["snowflake_file_format_resource", "snowflake_stage_resource"]
}

resource "snowflake_database" "cdebite" {
  name    = local.database_name
  comment = "CDEBite ${var.environment} environment"
}

resource "snowflake_schema" "layers" {
  for_each = toset(["RAW", "STAGING", "MARTS"])
  database = snowflake_database.cdebite.name
  name     = each.key
}

resource "snowflake_file_format" "parquet" {
  name        = "PARQUET_FMT"
  database    = snowflake_database.cdebite.name
  schema      = snowflake_schema.layers["RAW"].name
  format_type = "PARQUET"
}

resource "snowflake_stage" "data_lake" {
  name        = "DATA_LAKE_STAGE"
  database    = snowflake_database.cdebite.name
  schema      = snowflake_schema.layers["RAW"].name
  url         = "s3://${local.data_lake_bucket}/raw/"
  credentials = "AWS_KEY_ID='${var.aws_access_key_id}' AWS_SECRET_KEY='${var.aws_secret_access_key}'"
  file_format = "FORMAT_NAME = ${snowflake_database.cdebite.name}.${snowflake_schema.layers["RAW"].name}.${snowflake_file_format.parquet.name}"
}
