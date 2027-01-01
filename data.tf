// SPDX-FileCopyrightText: 2026 Daniel Morris <daniel@honestempire.com>
// SPDX-License-Identifier: MIT

data "aws_iam_policy_document" "assume_role" {
  version = "2012-10-17"

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    effect  = "Allow"

    condition {
      test     = "StringEquals"
      values   = [local.oidc_audience]
      variable = "${local.oidc_issuer}:aud"
    }

    condition {
      test     = "StringEquals"
      values   = [local.oidc_subject]
      variable = "${local.oidc_issuer}:sub"
    }

    principals {
      identifiers = [local.oidc_provider_arn]
      type        = "Federated"
    }
  }
}

data "aws_iam_policy_document" "audit_log" {
  version = "2012-10-17"

  # GitHub only writes objects, it never reads them back or lists the bucket.
  statement {
    actions   = ["s3:PutObject"]
    effect    = "Allow"
    resources = [format("%s/*", local.s3_bucket_arn)]
  }

  # S3 asks KMS for a data key on behalf of whoever writes an object, so the
  # role needs the key when the bucket is encrypted with one.
  dynamic "statement" {
    for_each = var.s3_kms_key_arn[*]

    content {
      actions   = ["kms:GenerateDataKey"]
      effect    = "Allow"
      resources = [statement.value]
    }
  }
}

data "aws_iam_policy_document" "s3_bucket" {
  version = "2012-10-17"

  # Requests made over plain HTTP are refused, whoever makes them.
  statement {
    actions   = ["s3:*"]
    effect    = "Deny"
    resources = [local.s3_bucket_arn, format("%s/*", local.s3_bucket_arn)]
    sid       = "DenyInsecureTransport"

    condition {
      test     = "Bool"
      values   = ["false"]
      variable = "aws:SecureTransport"
    }

    principals {
      identifiers = ["*"]
      type        = "*"
    }
  }
}

data "aws_iam_policy_document" "athena_results" {
  count = var.enable_athena ? 1 : 0

  statement {
    actions   = ["s3:*"]
    effect    = "Deny"
    resources = [local.athena_results_bucket_arn, format("%s/*", local.athena_results_bucket_arn)]
    sid       = "DenyInsecureTransport"

    condition {
      test     = "Bool"
      values   = ["false"]
      variable = "aws:SecureTransport"
    }

    principals {
      identifiers = ["*"]
      type        = "*"
    }
  }
}
