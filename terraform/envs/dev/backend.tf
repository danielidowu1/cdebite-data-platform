terraform {
  required_version = ">= 1.10"

  required_providers {
    aws       = { source = "hashicorp/aws", version = "~> 6.0" }
    snowflake = { source = "snowflakedb/snowflake", version = "~> 2.0" }
    google    = { source = "hashicorp/google", version = "~> 7.0" }
  }

  backend "s3" {
    bucket       = "cdebite-tfstate-idowu-2026"
    key          = "envs/dev/terraform.tfstate"
    region       = "eu-central-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = "eu-central-1"
  default_tags {
    tags = {
      Project = "cdebite"
      Owner   = "idowu"
      Env     = "dev"
    }
  }
}