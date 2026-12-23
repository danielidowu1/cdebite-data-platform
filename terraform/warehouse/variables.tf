variable "snowflake_organization" {
  type        = string
  description = "Snowflake organization name (first part of the account identifier)"
}

variable "snowflake_account" {
  type        = string
  description = "Snowflake account name (second part of the account identifier)"
}

variable "snowflake_user" {
  type    = string
  default = "TERRAFORM_SVC"
}

variable "snowflake_private_key_path" {
  type    = string
  default = "~/.snowflake/terraform_key.p8"
}

variable "snowflake_warehouse_size" {
  type    = string
  default = "XSMALL"
}

variable "aws_access_key_id" {
  type      = string
  sensitive = true
}

variable "aws_secret_access_key" {
  type      = string
  sensitive = true
}
variable "environment" {
  type        = string
  description = "Which environment to build: stg or prod"

  validation {
    condition     = contains(["stg", "prod"], var.environment)
    error_message = "environment must be stg or prod."
  }
}
