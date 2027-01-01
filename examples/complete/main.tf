// SPDX-FileCopyrightText: 2026 Daniel Morris <daniel@honestempire.com>
// SPDX-License-Identifier: MIT

locals {
  default_tags = merge({
    Example = "complete"
  }, var.tags)
}

module "oidc_github_audit_log" {
  source = "../.."

  enable_athena                 = var.enable_athena
  enterprise_slug               = var.enterprise_slug
  github_enterprise_subdomain   = var.github_enterprise_subdomain
  iam_role_name                 = "GitHubAuditLog"
  s3_bucket_prefix              = "github-audit-log-"
  s3_object_lock_mode           = var.s3_object_lock_mode
  s3_object_lock_retention_days = var.s3_object_lock_retention_days
  tags                          = local.default_tags
}
