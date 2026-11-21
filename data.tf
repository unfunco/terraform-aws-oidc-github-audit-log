// SPDX-FileCopyrightText: 2026 Daniel Morris <daniel@honestempire.com>
// SPDX-License-Identifier: MIT

data "aws_iam_policy_document" "assume_role" {
  count = var.create ? 1 : 0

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
  count = var.create ? 1 : 0

  version = "2012-10-17"

  # GitHub only writes objects, it never reads them back or lists the bucket.
  statement {
    actions   = ["s3:PutObject"]
    effect    = "Allow"
    resources = [format("%s/*", local.s3_bucket_arn)]
  }
}
