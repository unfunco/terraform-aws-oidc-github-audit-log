// SPDX-FileCopyrightText: 2026 Daniel Morris <daniel@honestempire.com>
// SPDX-License-Identifier: MIT

output "iam_role_arn" {
  description = "The ARN of the IAM role, entered as the ARN role when configuring the stream in GitHub."
  value       = var.create ? aws_iam_role.github[0].arn : ""
}

output "iam_role_name" {
  description = "The name of the IAM role."
  value       = var.create ? aws_iam_role.github[0].name : ""
}

output "oidc_provider_arn" {
  description = "The ARN of the OIDC provider."
  value       = local.oidc_provider_arn
}

output "oidc_provider_url" {
  description = "The URL of the OIDC provider."
  value       = var.create ? aws_iam_openid_connect_provider.github[0].url : ""
}

output "s3_bucket_arn" {
  description = "The ARN of the S3 bucket that receives the audit log."
  value       = local.s3_bucket_arn
}

output "s3_bucket_name" {
  description = "The name of the S3 bucket, entered as the bucket when configuring the stream in GitHub."
  value       = var.create ? aws_s3_bucket.audit_log[0].bucket : ""
}

output "s3_bucket_region" {
  description = "The region of the S3 bucket, entered as the region when configuring the stream in GitHub."
  value       = var.create ? aws_s3_bucket.audit_log[0].bucket_region : ""
}
