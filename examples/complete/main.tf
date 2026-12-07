// SPDX-FileCopyrightText: 2026 Daniel Morris <daniel@honestempire.com>
// SPDX-License-Identifier: MIT

locals {
  default_tags = merge({
    Example = "complete"
  }, var.tags)
}

module "oidc_github_audit_log" {
  source = "../.."

  enterprise_slug             = var.enterprise_slug
  github_enterprise_subdomain = var.github_enterprise_subdomain
  iam_role_name               = "GitHubAuditLog"
  tags                        = local.default_tags
}
