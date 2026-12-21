provider "snowflake" {
  organization_name = var.snowflake_organization
  account_name      = var.snowflake_account
  user              = var.snowflake_user
  role              = "ACCOUNTADMIN"
  authenticator     = "SNOWFLAKE_JWT"
  private_key       = file(pathexpand(var.snowflake_private_key_path))
}

resource "snowflake_warehouse" "transform" {
  name                = "CDEBITE_WH"
  warehouse_size      = var.snowflake_warehouse_size
  auto_suspend        = 60
  auto_resume         = true
  initially_suspended = true
}

resource "snowflake_database" "cdebite" {
  name    = "CDEBITE"
  comment = "CDEBite unified analytics warehouse"
}

resource "snowflake_schema" "layers" {
  for_each = toset(["RAW", "STAGING", "MARTS"])
  database = snowflake_database.cdebite.name
  name     = each.key
}