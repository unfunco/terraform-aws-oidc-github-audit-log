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

run "create_nothing" {
  variables {
    create = false
  }

  command = plan

  assert {
    condition     = length(aws_iam_openid_connect_provider.github) == 0
    error_message = "OIDC provider was created when it should not have been"
  }

  assert {
    condition     = length(aws_iam_role.github) == 0
    error_message = "IAM role was created when it should not have been"
  }

  assert {
    condition     = length(aws_iam_role_policy.audit_log) == 0
    error_message = "IAM role policy was created when it should not have been"
  }

  assert {
    condition     = length(aws_s3_bucket.audit_log) == 0
    error_message = "S3 bucket was created when it should not have been"
  }

  assert {
    condition     = length(aws_s3_bucket_public_access_block.audit_log) == 0
    error_message = "S3 bucket public access block was created when it should not have been"
  }

  assert {
    condition = alltrue([
      output.iam_role_arn == "",
      output.iam_role_name == "",
      output.oidc_provider_arn == "",
      output.oidc_provider_url == "",
      output.s3_bucket_arn == "",
      output.s3_bucket_name == "",
      output.s3_bucket_region == "",
    ])
    error_message = "Outputs should be empty when nothing is created"
  }
}

run "create_everything" {
  variables {
    enterprise_slug = "unfunco"
  }

  command = plan

  assert {
    condition     = length(aws_iam_openid_connect_provider.github) == 1
    error_message = "OIDC provider was not created when it should have been"
  }

  assert {
    condition     = length(aws_iam_role.github) == 1
    error_message = "IAM role was not created when it should have been"
  }

  assert {
    condition     = length(aws_s3_bucket.audit_log) == 1
    error_message = "S3 bucket was not created when it should have been"
  }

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
    condition     = toset(aws_iam_openid_connect_provider.github[0].client_id_list) == toset(["sts.amazonaws.com"])
    error_message = "OIDC provider should only accept the sts.amazonaws.com audience"
  }
}

run "assume_role_policy_trusts_oidc_provider" {
  variables {
    enterprise_slug = "unfunco"
  }

  command = plan

  assert {
    condition     = length(jsondecode(data.aws_iam_policy_document.assume_role[0].json).Statement) == 1
    error_message = "Assume role policy should contain a single statement"
  }

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.assume_role[0].json).Statement[0].Action == "sts:AssumeRoleWithWebIdentity"
    error_message = "Assume role policy should only allow sts:AssumeRoleWithWebIdentity"
  }

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.assume_role[0].json).Statement[0].Principal.Federated == output.oidc_provider_arn
    error_message = "Assume role policy should trust the created OIDC provider"
  }

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.assume_role[0].json).Statement[0].Condition.StringEquals["oidc-configuration.audit-log.githubusercontent.com:aud"] == "sts.amazonaws.com"
    error_message = "Audience claim should be restricted to sts.amazonaws.com"
  }
}

run "sub_claim_uses_enterprise_slug" {
  variables {
    enterprise_slug = "Octo-Enterprise"
  }

  command = plan

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.assume_role[0].json).Statement[0].Condition.StringEquals["oidc-configuration.audit-log.githubusercontent.com:sub"] == "https://github.com/Octo-Enterprise"
    error_message = "Sub claim should be the github.com enterprise URL with the case of the slug preserved"
  }
}

run "sub_claim_uses_data_residency_subdomain" {
  variables {
    github_enterprise_subdomain = "acme"
  }

  command = plan

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.assume_role[0].json).Statement[0].Condition.StringEquals["oidc-configuration.audit-log.githubusercontent.com:sub"] == "https://acme.ghe.com"
    error_message = "Sub claim should be the GHE.com tenant URL without an enterprise slug path"
  }

  assert {
    condition     = output.oidc_provider_url == "https://oidc-configuration.audit-log.githubusercontent.com"
    error_message = "Data residency should use the same issuer as github.com"
  }

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.assume_role[0].json).Statement[0].Condition.StringEquals["oidc-configuration.audit-log.githubusercontent.com:aud"] == "sts.amazonaws.com"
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
    condition     = length(jsondecode(data.aws_iam_policy_document.audit_log[0].json).Statement) == 1
    error_message = "IAM role policy should contain a single statement"
  }

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.audit_log[0].json).Statement[0].Action == "s3:PutObject"
    error_message = "IAM role policy should only allow s3:PutObject"
  }

  assert {
    condition     = jsondecode(data.aws_iam_policy_document.audit_log[0].json).Statement[0].Resource == "arn:aws:s3:::github-audit-log-20261121000000000000000001/*"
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
      aws_s3_bucket_public_access_block.audit_log[0].block_public_acls,
      aws_s3_bucket_public_access_block.audit_log[0].block_public_policy,
      aws_s3_bucket_public_access_block.audit_log[0].ignore_public_acls,
      aws_s3_bucket_public_access_block.audit_log[0].restrict_public_buckets,
    ])
    error_message = "S3 bucket should block all forms of public access"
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
    condition     = aws_iam_openid_connect_provider.github[0].tags["Environment"] == "test"
    error_message = "Tags should be applied to the OIDC provider"
  }

  assert {
    condition     = aws_iam_role.github[0].tags["Environment"] == "test"
    error_message = "Tags should be applied to the IAM role"
  }

  assert {
    condition     = aws_s3_bucket.audit_log[0].tags["Environment"] == "test"
    error_message = "Tags should be applied to the S3 bucket"
  }
}
