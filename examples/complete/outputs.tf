// SPDX-FileCopyrightText: 2026 Daniel Morris <daniel@honestempire.com>
// SPDX-License-Identifier: MIT

output "athena_database_name" {
  description = "The Glue database to select in Athena, when enabled."
  value       = module.oidc_github_audit_log.athena_database_name
}

output "athena_workgroup_name" {
  description = "The Athena workgroup to select in the query editor, when enabled."
  value       = module.oidc_github_audit_log.athena_workgroup_name
}

output "iam_role_arn" {
  description = "Enter as the ARN role when configuring the stream in GitHub."
  value       = module.oidc_github_audit_log.iam_role_arn
}

output "s3_bucket_name" {
  description = "Enter as the bucket when configuring the stream in GitHub."
  value       = module.oidc_github_audit_log.s3_bucket_name
}

output "s3_bucket_region" {
  description = "Enter as the region when configuring the stream in GitHub."
  value       = module.oidc_github_audit_log.s3_bucket_region
}
