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
  bucket        = var.s3_bucket_name
  bucket_prefix = var.s3_bucket_name == null ? coalesce(var.s3_bucket_prefix, "github-audit-log-") : null
  tags          = var.tags
}

# The audit log is write once, read many. Every object GitHub writes is
# retained from the moment it is written, the retention applies to the object
# version and so an overwrite or a delete leaves the original in place.
resource "aws_s3_bucket_object_lock_configuration" "audit_log" {
  # Object Lock can only be enabled on a versioned bucket, referring to the
  # bucket through the versioning resource orders the two. It is enabled here
  # rather than on the bucket so that an existing bucket is not replaced.
  bucket = aws_s3_bucket_versioning.audit_log.bucket

  rule {
    default_retention {
      days = var.s3_object_lock_retention_days
      mode = var.s3_object_lock_mode
    }
  }
}

# Access control lists are disabled, access to the bucket is governed by
# policies alone and every object is owned by the account that owns the bucket.
resource "aws_s3_bucket_ownership_controls" "audit_log" {
  bucket = aws_s3_bucket.audit_log.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }

  # S3 rejects a change to the ownership controls, the policy or the public
  # access block of a bucket while another of them is in progress, so the three
  # are applied one after another.
  depends_on = [aws_s3_bucket_policy.audit_log]
}

resource "aws_s3_bucket_policy" "audit_log" {
  bucket = aws_s3_bucket.audit_log.id
  policy = data.aws_iam_policy_document.s3_bucket.json

  depends_on = [aws_s3_bucket_public_access_block.audit_log]
}

resource "aws_s3_bucket_public_access_block" "audit_log" {
  block_public_acls       = true
  block_public_policy     = true
  bucket                  = aws_s3_bucket.audit_log.id
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "audit_log" {
  bucket = aws_s3_bucket.audit_log.id

  rule {
    bucket_key_enabled = var.s3_kms_key_arn != null

    apply_server_side_encryption_by_default {
      kms_master_key_id = var.s3_kms_key_arn
      sse_algorithm     = var.s3_kms_key_arn != null ? "aws:kms" : "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "audit_log" {
  bucket = aws_s3_bucket.audit_log.id

  versioning_configuration {
    status = "Enabled"
  }
}
