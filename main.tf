// SPDX-FileCopyrightText: 2026 Daniel Morris <daniel@honestempire.com>
// SPDX-License-Identifier: MIT

locals {
  enterprise_slug_path = var.enterprise_slug != "" ? format("/%s", var.enterprise_slug) : ""

  github_domain = var.github_enterprise_subdomain != "" ? format("%s.ghe.com", var.github_enterprise_subdomain) : "github.com"

  # The audience GitHub documents for audit log streaming, it is a fixed value
  # rather than one derived from the partition of the AWS provider.
  oidc_audience = "sts.amazonaws.com"

  # Audit log streaming tokens come from a single issuer, whether the
  # enterprise is hosted on github.com or on GHE.com with data residency.
  # Only the subject claim identifies the enterprise.
  oidc_issuer       = "oidc-configuration.audit-log.githubusercontent.com"
  oidc_provider_url = format("https://%s", local.oidc_issuer)

  # Enterprises on github.com are identified by their slug, for example
  # https://github.com/acme, and enterprises on GHE.com are identified by
  # their subdomain alone, for example https://acme.ghe.com.
  oidc_subject = format("https://%s%s", local.github_domain, local.enterprise_slug_path)

  # The policy documents refer to these ARNs through local values, a data
  # source that refers directly to a managed resource is not read until that
  # resource has no pending changes, which would hide the policies from plans.
  oidc_provider_arn = aws_iam_openid_connect_provider.github.arn
  s3_bucket_arn     = aws_s3_bucket.audit_log.arn
}

resource "aws_iam_openid_connect_provider" "github" {
  client_id_list = [local.oidc_audience]
  tags           = var.tags
  url            = local.oidc_provider_url
}

resource "aws_iam_role" "github" {
  assume_role_policy = data.aws_iam_policy_document.assume_role.json
  description        = "Assumed by GitHub to stream the enterprise audit log to S3."
  name               = var.iam_role_name
  tags               = var.tags
}

resource "aws_iam_role_policy" "audit_log" {
  name   = "AuditLogStreaming"
  policy = data.aws_iam_policy_document.audit_log.json
  role   = aws_iam_role.github.id
}

resource "aws_s3_bucket" "audit_log" {
  bucket_prefix = "github-audit-log-"
  tags          = var.tags
}

resource "aws_s3_bucket_public_access_block" "audit_log" {
  block_public_acls       = true
  block_public_policy     = true
  bucket                  = aws_s3_bucket.audit_log.id
  ignore_public_acls      = true
  restrict_public_buckets = true
}
