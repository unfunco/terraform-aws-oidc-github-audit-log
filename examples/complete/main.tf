provider "aws" {}

module "oidc_github_audit_log" {
  source = "../.."

  enterprise_slug             = var.enterprise_slug
  github_enterprise_subdomain = var.github_enterprise_subdomain
  iam_role_name               = "GitHubAuditLog"

  tags = {
    Example = "complete"
  }
}
