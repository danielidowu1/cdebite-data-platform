terraform {
  required_version = ">= 1.10"

  required_providers {
    snowflake = { source = "snowflakedb/snowflake", version = "~> 2.0" }
  }

  backend "s3" {
    bucket       = "cdebite-tfstate-idowu-2026"
    region       = "eu-central-1"
    encrypt      = true
    use_lockfile = true
  }
}
