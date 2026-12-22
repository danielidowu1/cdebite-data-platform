variable "gcp_project_id" {
  type    = string
  default = "cdebite-518506"
}

provider "google" {
  project = var.gcp_project_id
}

resource "google_project_service" "apis" {
  for_each           = toset(["sheets.googleapis.com", "drive.googleapis.com"])
  service            = each.value
  disable_on_destroy = false
}

resource "google_service_account" "extractor" {
  account_id   = "cdebite-extractor"
  display_name = "CDEBite Google Sheets extractor"
}

output "extractor_email" {
  value = google_service_account.extractor.email
}