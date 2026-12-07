// SPDX-FileCopyrightText: 2026 Daniel Morris <daniel@honestempire.com>
// SPDX-License-Identifier: MIT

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
