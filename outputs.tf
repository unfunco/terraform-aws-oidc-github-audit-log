// SPDX-FileCopyrightText: 2026 Daniel Morris <daniel@honestempire.com>
// SPDX-License-Identifier: MIT

output "athena_database_name" {
  description = "The Glue database to select in Athena, or null when Athena is disabled."
  value       = var.enable_athena ? aws_glue_catalog_database.audit_log[0].name : null
}

output "athena_named_query_ids" {
  description = "IDs of the saved Athena queries, keyed by purpose. Empty when Athena is disabled."
  value       = { for key, query in aws_athena_named_query.audit_log : key => query.id }
}

output "athena_query_results_bucket_name" {
  description = "The private S3 bucket for Athena query results, or null when Athena is disabled."
  value       = var.enable_athena ? aws_s3_bucket.athena_results[0].bucket : null
}

output "athena_table_name" {
  description = "The Glue table to query in Athena, or null when Athena is disabled."
  value       = var.enable_athena ? aws_glue_catalog_table.audit_log[0].name : null
}

output "athena_workgroup_name" {
  description = "The Athena workgroup to select in the query editor, or null when Athena is disabled."
  value       = var.enable_athena ? aws_athena_workgroup.audit_log[0].name : null
}

output "iam_role_arn" {
  description = "The ARN of the IAM role, entered as the ARN role when configuring the stream in GitHub."
  value       = aws_iam_role.github.arn
}

output "iam_role_name" {
  description = "The name of the IAM role."
  value       = aws_iam_role.github.name
}

output "oidc_provider_arn" {
  description = "The ARN of the OIDC provider."
  value       = local.oidc_provider_arn
}

output "oidc_provider_url" {
  description = "The URL of the OIDC provider."
  value       = aws_iam_openid_connect_provider.github.url
}

output "s3_bucket_arn" {
  description = "The ARN of the S3 bucket that receives the audit log."
  value       = local.s3_bucket_arn
}

output "s3_bucket_name" {
  description = "The name of the S3 bucket, entered as the bucket when configuring the stream in GitHub."
  value       = aws_s3_bucket.audit_log.bucket
}

output "s3_bucket_region" {
  description = "The region of the S3 bucket, entered as the region when configuring the stream in GitHub."
  value       = aws_s3_bucket.audit_log.bucket_region
}
