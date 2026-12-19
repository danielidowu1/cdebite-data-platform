variable "alert_email" {
  type        = string
  description = "Email that receives pipeline failure alerts"
}

resource "aws_sns_topic" "pipeline_alerts" {
  name = "cdebite-idowu-pipeline-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.pipeline_alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

output "alerts_topic_arn" {
  value = aws_sns_topic.pipeline_alerts.arn
}