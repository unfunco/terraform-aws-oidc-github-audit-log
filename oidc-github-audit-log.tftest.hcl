// SPDX-FileCopyrightText: 2026 Daniel Morris <daniel@honestempire.com>
// SPDX-License-Identifier: MIT

provider "aws" {
  access_key                  = "mock"
  region                      = "eu-west-1"
  secret_key                  = "mock"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
}

override_resource {
  override_during = plan

  target = aws_iam_openid_connect_provider.github
  values = {
    arn = "arn:aws:iam::123456789012:oidc-provider/oidc-configuration.audit-log.githubusercontent.com"
  }
}

override_resource {
  override_during = plan

  target = aws_iam_role.github
  values = {
    arn = "arn:aws:iam::123456789012:role/GitHubAuditLog"
  }
}

override_resource {
  override_during = plan

  target = aws_s3_bucket.audit_log
  values = {
    arn           = "arn:aws:s3:::github-audit-log-20261121000000000000000001"
    bucket        = "github-audit-log-20261121000000000000000001"
    bucket_region = "eu-west-1"
  }
}

run "resources_are_created" {
  variables {
    enterprise_slug = "unfunco"
  }

  command = plan

  assert {
    condition     = output.iam_role_arn == "arn:aws:iam::123456789012:role/GitHubAuditLog"
    error_message = "IAM role ARN output should expose the ARN of the created role"
  }

  assert {
    condition     = output.iam_role_name == "GitHubAuditLog"
    error_message = "IAM role should be named GitHubAuditLog by default"
  }

  assert {
    condition     = output.s3_bucket_name == "github-audit-log-20261121000000000000000001"
    error_message = "S3 bucket name output should expose the name of the created bucket"
  }

  assert {
    condition     = output.s3_bucket_region == "eu-west-1"
    error_message = "S3 bucket region output should expose the region of the created bucket"
  }
}

run "oidc_provider_uses_audit_log_issuer" {
  variables {
    enterprise_slug = "unfunco"
  }

  command = plan

  assert {
    condition     = output.oidc_provider_url == "https://oidc-configuration.audit-log.githubusercontent.com"
    error_message = "OIDC provider URL should be the audit log streaming issuer"
  }

  assert {
    condition     = toset(aws_iam_openid_connect_provider.github.client_id_list) == toset(["sts.amazonaws.com"])
    error_message = "OIDC provider should only accept the sts.amazonaws.com audience"
  }
}

run "assume_role_policy_trusts_oidc_provider" {
  variables {
    enterprise_slug = "unfunco"
  }

  command = plan

  assert {
    condition     = length(jsondecode(data.aws_iam_policy_document.assume_role.json).Statement) == 1
    error_message = "Assume role policy should contain a single statement"
  }

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.assume_role.json).Statement[0].Action == "sts:AssumeRoleWithWebIdentity"
    error_message = "Assume role policy should only allow sts:AssumeRoleWithWebIdentity"
  }

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.assume_role.json).Statement[0].Principal.Federated == output.oidc_provider_arn
    error_message = "Assume role policy should trust the created OIDC provider"
  }

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.assume_role.json).Statement[0].Condition.StringEquals["oidc-configuration.audit-log.githubusercontent.com:aud"] == "sts.amazonaws.com"
    error_message = "Audience claim should be restricted to sts.amazonaws.com"
  }
}

run "sub_claim_uses_enterprise_slug" {
  variables {
    enterprise_slug = "Octo-Enterprise"
  }

  command = plan

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.assume_role.json).Statement[0].Condition.StringEquals["oidc-configuration.audit-log.githubusercontent.com:sub"] == "https://github.com/Octo-Enterprise"
    error_message = "Sub claim should be the github.com enterprise URL with the case of the slug preserved"
  }
}

run "sub_claim_uses_data_residency_subdomain" {
  variables {
    github_enterprise_subdomain = "acme"
  }

  command = plan

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.assume_role.json).Statement[0].Condition.StringEquals["oidc-configuration.audit-log.githubusercontent.com:sub"] == "https://acme.ghe.com"
    error_message = "Sub claim should be the GHE.com tenant URL without an enterprise slug path"
  }

  assert {
    condition     = output.oidc_provider_url == "https://oidc-configuration.audit-log.githubusercontent.com"
    error_message = "Data residency should use the same issuer as github.com"
  }

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.assume_role.json).Statement[0].Condition.StringEquals["oidc-configuration.audit-log.githubusercontent.com:aud"] == "sts.amazonaws.com"
    error_message = "Data residency should keep the audience claim restricted to sts.amazonaws.com"
  }
}

run "enterprise_is_required" {
  command = plan

  expect_failures = [var.enterprise_slug]
}

run "enterprise_slug_conflicts_with_data_residency_subdomain" {
  variables {
    enterprise_slug             = "unfunco"
    github_enterprise_subdomain = "acme"
  }

  command = plan

  expect_failures = [var.enterprise_slug]
}

run "enterprise_slug_rejects_urls" {
  variables {
    enterprise_slug = "https://github.com/unfunco"
  }

  command = plan

  expect_failures = [var.enterprise_slug]
}

run "data_residency_subdomain_rejects_hostnames" {
  variables {
    github_enterprise_subdomain = "acme.ghe.com"
  }

  command = plan

  expect_failures = [var.github_enterprise_subdomain]
}

run "data_residency_subdomain_rejects_uppercase" {
  variables {
    github_enterprise_subdomain = "Acme"
  }

  command = plan

  expect_failures = [var.github_enterprise_subdomain]
}

run "iam_role_policy_only_allows_writing_objects" {
  variables {
    enterprise_slug = "unfunco"
  }

  command = plan

  assert {
    condition     = length(jsondecode(data.aws_iam_policy_document.audit_log.json).Statement) == 1
    error_message = "IAM role policy should contain a single statement"
  }

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.audit_log.json).Statement[0].Action == "s3:PutObject"
    error_message = "IAM role policy should only allow s3:PutObject"
  }

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.audit_log.json).Statement[0].Resource == "arn:aws:s3:::github-audit-log-20261121000000000000000001/*"
    error_message = "IAM role policy should be scoped to the objects in the created bucket"
  }
}

run "s3_bucket_blocks_public_access" {
  variables {
    enterprise_slug = "unfunco"
  }

  command = plan

  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.audit_log.block_public_acls,
      aws_s3_bucket_public_access_block.audit_log.block_public_policy,
      aws_s3_bucket_public_access_block.audit_log.ignore_public_acls,
      aws_s3_bucket_public_access_block.audit_log.restrict_public_buckets,
    ])
    error_message = "S3 bucket should block all forms of public access"
  }
}

run "iam_role_policy_allows_data_keys_from_kms_key" {
  variables {
    enterprise_slug = "unfunco"
    s3_kms_key_arn  = "arn:aws:kms:eu-west-1:123456789012:key/1234abcd-12ab-34cd-56ef-1234567890ab"
  }

  command = plan

  assert {
    condition     = length(jsondecode(data.aws_iam_policy_document.audit_log.json).Statement) == 2
    error_message = "IAM role policy should contain a statement for the bucket and a statement for the KMS key"
  }

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.audit_log.json).Statement[1].Action == "kms:GenerateDataKey"
    error_message = "IAM role policy should only allow kms:GenerateDataKey on the KMS key"
  }

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.audit_log.json).Statement[1].Resource == "arn:aws:kms:eu-west-1:123456789012:key/1234abcd-12ab-34cd-56ef-1234567890ab"
    error_message = "IAM role policy should be scoped to the given KMS key"
  }
}

run "s3_bucket_name_is_generated_by_default" {
  variables {
    enterprise_slug = "unfunco"
  }

  command = plan

  assert {
    condition     = aws_s3_bucket.audit_log.bucket_prefix == "github-audit-log-"
    error_message = "S3 bucket should be given a unique name beginning with github-audit-log- by default"
  }
}

run "s3_bucket_name_can_be_set" {
  variables {
    enterprise_slug = "unfunco"
    s3_bucket_name  = "unfunco-audit-log"
  }

  command = plan

  assert {
    condition     = aws_s3_bucket.audit_log.bucket == "unfunco-audit-log"
    error_message = "S3 bucket should be given the exact name that was set"
  }

  assert {
    condition     = output.s3_bucket_name == "unfunco-audit-log"
    error_message = "S3 bucket name output should expose the name that was set"
  }
}

run "s3_bucket_prefix_can_be_set" {
  variables {
    enterprise_slug  = "unfunco"
    s3_bucket_prefix = "unfunco-audit-log-"
  }

  command = plan

  assert {
    condition     = aws_s3_bucket.audit_log.bucket_prefix == "unfunco-audit-log-"
    error_message = "S3 bucket should be given a unique name beginning with the prefix that was set"
  }
}

run "s3_bucket_name_conflicts_with_prefix" {
  variables {
    enterprise_slug  = "unfunco"
    s3_bucket_name   = "unfunco-audit-log"
    s3_bucket_prefix = "unfunco-audit-log-"
  }

  command = plan

  expect_failures = [var.s3_bucket_name]
}

run "s3_bucket_name_rejects_invalid_names" {
  variables {
    enterprise_slug = "unfunco"
    s3_bucket_name  = "Unfunco_Audit_Log"
  }

  command = plan

  expect_failures = [var.s3_bucket_name]
}

run "s3_bucket_prefix_rejects_prefixes_too_long_for_unique_suffix" {
  variables {
    enterprise_slug  = "unfunco"
    s3_bucket_prefix = "unfunco-github-enterprise-audit-log-eu-"
  }

  command = plan

  expect_failures = [var.s3_bucket_prefix]
}

run "s3_bucket_is_versioned" {
  variables {
    enterprise_slug = "unfunco"
  }

  command = plan

  assert {
    condition     = aws_s3_bucket_versioning.audit_log.versioning_configuration[0].status == "Enabled"
    error_message = "S3 bucket should be versioned, Object Lock depends on it"
  }
}

run "s3_bucket_retains_objects_in_compliance_mode_by_default" {
  variables {
    enterprise_slug = "unfunco"
  }

  command = plan

  assert {
    condition     = aws_s3_bucket_object_lock_configuration.audit_log.object_lock_enabled == "Enabled"
    error_message = "S3 bucket should have Object Lock enabled"
  }

  assert {
    condition     = aws_s3_bucket_object_lock_configuration.audit_log.rule[0].default_retention[0].mode == "COMPLIANCE"
    error_message = "S3 bucket should retain objects in compliance mode by default"
  }

  assert {
    condition     = aws_s3_bucket_object_lock_configuration.audit_log.rule[0].default_retention[0].days == 365
    error_message = "S3 bucket should retain objects for 365 days by default"
  }
}

run "s3_object_lock_retention_can_be_set" {
  variables {
    enterprise_slug               = "unfunco"
    s3_object_lock_mode           = "GOVERNANCE"
    s3_object_lock_retention_days = 2557
  }

  command = plan

  assert {
    condition     = aws_s3_bucket_object_lock_configuration.audit_log.rule[0].default_retention[0].mode == "GOVERNANCE"
    error_message = "S3 bucket should retain objects in the mode that was set"
  }

  assert {
    condition     = aws_s3_bucket_object_lock_configuration.audit_log.rule[0].default_retention[0].days == 2557
    error_message = "S3 bucket should retain objects for the number of days that was set"
  }
}

run "s3_object_lock_mode_rejects_unknown_modes" {
  variables {
    enterprise_slug     = "unfunco"
    s3_object_lock_mode = "governance"
  }

  command = plan

  expect_failures = [var.s3_object_lock_mode]
}

run "s3_object_lock_retention_rejects_zero_days" {
  variables {
    enterprise_slug               = "unfunco"
    s3_object_lock_retention_days = 0
  }

  command = plan

  expect_failures = [var.s3_object_lock_retention_days]
}

run "s3_object_lock_retention_rejects_part_days" {
  variables {
    enterprise_slug               = "unfunco"
    s3_object_lock_retention_days = 1.5
  }

  command = plan

  expect_failures = [var.s3_object_lock_retention_days]
}

run "s3_bucket_is_encrypted_with_s3_managed_keys_by_default" {
  variables {
    enterprise_slug = "unfunco"
  }

  command = plan

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.audit_log.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "AES256"
    error_message = "S3 bucket should be encrypted with keys managed by S3 by default"
  }

  assert {
    condition     = !one(aws_s3_bucket_server_side_encryption_configuration.audit_log.rule).bucket_key_enabled
    error_message = "S3 bucket should not use a bucket key without a KMS key"
  }
}

run "s3_bucket_can_be_encrypted_with_kms_key" {
  variables {
    enterprise_slug = "unfunco"
    s3_kms_key_arn  = "arn:aws:kms:eu-west-1:123456789012:key/1234abcd-12ab-34cd-56ef-1234567890ab"
  }

  command = plan

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.audit_log.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "aws:kms"
    error_message = "S3 bucket should be encrypted with KMS when a key is given"
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.audit_log.rule).apply_server_side_encryption_by_default[0].kms_master_key_id == "arn:aws:kms:eu-west-1:123456789012:key/1234abcd-12ab-34cd-56ef-1234567890ab"
    error_message = "S3 bucket should be encrypted with the KMS key that was given"
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.audit_log.rule).bucket_key_enabled
    error_message = "S3 bucket should use a bucket key to reduce requests to KMS"
  }
}

run "s3_kms_key_rejects_aliases" {
  variables {
    enterprise_slug = "unfunco"
    s3_kms_key_arn  = "alias/audit-log"
  }

  command = plan

  expect_failures = [var.s3_kms_key_arn]
}

run "s3_bucket_disables_access_control_lists" {
  variables {
    enterprise_slug = "unfunco"
  }

  command = plan

  assert {
    condition     = aws_s3_bucket_ownership_controls.audit_log.rule[0].object_ownership == "BucketOwnerEnforced"
    error_message = "S3 bucket should enforce bucket owner ownership, which disables access control lists"
  }
}

run "s3_bucket_policy_denies_insecure_transport" {
  variables {
    enterprise_slug = "unfunco"
  }

  command = plan

  assert {
    condition     = length(jsondecode(data.aws_iam_policy_document.s3_bucket.json).Statement) == 1
    error_message = "S3 bucket policy should contain a single statement"
  }

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.s3_bucket.json).Statement[0].Effect == "Deny"
    error_message = "S3 bucket policy should deny rather than allow"
  }

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.s3_bucket.json).Statement[0].Principal == "*"
    error_message = "S3 bucket policy should apply to every principal"
  }

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.s3_bucket.json).Statement[0].Condition.Bool["aws:SecureTransport"] == "false"
    error_message = "S3 bucket policy should only deny requests that are not made over TLS"
  }

  assert {
    condition = toset(jsondecode(data.aws_iam_policy_document.s3_bucket.json).Statement[0].Resource) == toset([
      "arn:aws:s3:::github-audit-log-20261121000000000000000001",
      "arn:aws:s3:::github-audit-log-20261121000000000000000001/*",
    ])
    error_message = "S3 bucket policy should cover the bucket and the objects in it"
  }
}

run "tags_are_applied_to_all_taggable_resources" {
  variables {
    enterprise_slug = "unfunco"
    tags = {
      Environment = "test"
    }
  }

  command = plan

  assert {
    condition     = aws_iam_openid_connect_provider.github.tags["Environment"] == "test"
    error_message = "Tags should be applied to the OIDC provider"
  }

  assert {
    condition     = aws_iam_role.github.tags["Environment"] == "test"
    error_message = "Tags should be applied to the IAM role"
  }

  assert {
    condition     = aws_s3_bucket.audit_log.tags["Environment"] == "test"
    error_message = "Tags should be applied to the S3 bucket"
  }
}
