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

override_resource {
  override_during = plan

  target = aws_s3_bucket.athena_results
  values = {
    arn    = "arn:aws:s3:::github-audit-log-athena-20261121000000000000001"
    bucket = "github-audit-log-athena-20261121000000000000001"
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

run "athena_is_opt_in" {
  variables {
    enterprise_slug = "unfunco"
  }

  command = plan

  assert {
    condition = alltrue([
      length(aws_glue_catalog_database.audit_log) == 0,
      length(aws_glue_catalog_table.audit_log) == 0,
      length(aws_athena_workgroup.audit_log) == 0,
      length(aws_athena_named_query.audit_log) == 0,
      length(aws_s3_bucket.athena_results) == 0,
      length(data.aws_iam_policy_document.athena_results) == 0,
    ])
    error_message = "Athena and Glue resources should not be created unless enabled"
  }

  assert {
    condition = alltrue([
      output.athena_database_name == null,
      output.athena_table_name == null,
      output.athena_workgroup_name == null,
      output.athena_query_results_bucket_name == null,
      length(output.athena_named_query_ids) == 0,
    ])
    error_message = "Athena outputs should be empty when disabled"
  }
}

run "athena_creates_queryable_glue_table" {
  variables {
    enable_athena   = true
    enterprise_slug = "unfunco"
  }

  command = plan

  assert {
    condition = alltrue([
      output.athena_database_name == "github_audit_log",
      output.athena_table_name == "events",
      output.athena_workgroup_name == "github-audit-log",
      output.athena_query_results_bucket_name == "github-audit-log-athena-20261121000000000000001",
      length(output.athena_named_query_ids) == 5,
    ])
    error_message = "Athena should expose its database, table, workgroup, results bucket and saved queries"
  }

  assert {
    condition = alltrue([
      aws_glue_catalog_table.audit_log[0].table_type == "EXTERNAL_TABLE",
      aws_glue_catalog_table.audit_log[0].parameters["projection.enabled"] == "true",
      aws_glue_catalog_table.audit_log[0].parameters["classification"] == "json",
      aws_glue_catalog_table.audit_log[0].parameters["compressionType"] == "gzip",
      aws_glue_catalog_table.audit_log[0].parameters["storage.location.template"] == "s3://github-audit-log-20261121000000000000000001/$${year}/$${month}/$${day}/$${hour}/",
      aws_glue_catalog_table.audit_log[0].parameters["projection.year.range"] == "2020,2100",
      aws_glue_catalog_table.audit_log[0].parameters["projection.year.digits"] == "4",
      aws_glue_catalog_table.audit_log[0].parameters["projection.month.range"] == "01,12",
      aws_glue_catalog_table.audit_log[0].parameters["projection.month.digits"] == "2",
      aws_glue_catalog_table.audit_log[0].parameters["projection.day.range"] == "01,31",
      aws_glue_catalog_table.audit_log[0].parameters["projection.hour.range"] == "00,23",
    ])
    error_message = "Glue should project GitHub's year/month/day/hour paths and recognize gzip JSON"
  }

  assert {
    condition = alltrue([
      join(",", aws_glue_catalog_table.audit_log[0].partition_keys[*].name) == "year,month,day,hour",
      aws_glue_catalog_table.audit_log[0].storage_descriptor[0].location == "s3://github-audit-log-20261121000000000000000001/",
      aws_glue_catalog_table.audit_log[0].storage_descriptor[0].stored_as_sub_directories,
      aws_glue_catalog_table.audit_log[0].storage_descriptor[0].input_format == "com.amazon.ionhiveserde.formats.IonInputFormat",
      aws_glue_catalog_table.audit_log[0].storage_descriptor[0].output_format == "com.amazon.ionhiveserde.formats.IonOutputFormat",
      aws_glue_catalog_table.audit_log[0].storage_descriptor[0].ser_de_info[0].serialization_library == "com.amazon.ionhiveserde.IonHiveSerDe",
      aws_glue_catalog_table.audit_log[0].storage_descriptor[0].ser_de_info[0].parameters["ion.path_extractor.case_sensitive"] == "true",
      aws_glue_catalog_table.audit_log[0].storage_descriptor[0].ser_de_info[0].parameters["ion.event_timestamp.path_extractor"] == "(\"@timestamp\")",
      aws_glue_catalog_table.audit_log[0].storage_descriptor[0].ser_de_info[0].parameters["ion.document_id.path_extractor"] == "(\"_document_id\")",
    ])
    error_message = "Glue should map the real GitHub field names and include minute subdirectories"
  }

  assert {
    condition = alltrue([
      { for column in aws_glue_catalog_table.audit_log[0].storage_descriptor[0].columns : column.name => column.type }["event_timestamp"] == "bigint",
      { for column in aws_glue_catalog_table.audit_log[0].storage_descriptor[0].columns : column.name => column.type }["document_id"] == "string",
      { for column in aws_glue_catalog_table.audit_log[0].storage_descriptor[0].columns : column.name => column.type }["actor_location"] == "struct<country_code:string>",
      { for column in aws_glue_catalog_table.audit_log[0].storage_descriptor[0].columns : column.name => column.type }["runner_labels"] == "array<string>",
      { for column in aws_glue_catalog_table.audit_log[0].storage_descriptor[0].columns : column.name => column.type }["conclusion"] == "string",
      { for column in aws_glue_catalog_table.audit_log[0].storage_descriptor[0].columns : column.name => column.type }["audit_log_stream_result"] == "string",
    ])
    error_message = "Glue should expose common GitHub event, workflow and stream health fields"
  }
}

run "athena_workgroup_and_results_bucket_are_private" {
  variables {
    enable_athena   = true
    enterprise_slug = "unfunco"
    tags            = { Environment = "test" }
  }

  command = plan

  assert {
    condition = alltrue([
      aws_athena_workgroup.audit_log[0].configuration[0].enforce_workgroup_configuration,
      aws_athena_workgroup.audit_log[0].configuration[0].publish_cloudwatch_metrics_enabled,
      aws_athena_workgroup.audit_log[0].force_destroy,
      aws_athena_workgroup.audit_log[0].configuration[0].bytes_scanned_cutoff_per_query == 10737418240,
      aws_athena_workgroup.audit_log[0].configuration[0].result_configuration[0].output_location == "s3://github-audit-log-athena-20261121000000000000001/",
      aws_athena_workgroup.audit_log[0].configuration[0].result_configuration[0].encryption_configuration[0].encryption_option == "SSE_S3",
      aws_s3_bucket.athena_results[0].bucket_prefix == "github-audit-log-athena-",
      aws_s3_bucket.athena_results[0].force_destroy,
    ])
    error_message = "Athena should enforce a private results location, S3 encryption and a per-query cutoff"
  }

  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.athena_results[0].block_public_acls,
      aws_s3_bucket_public_access_block.athena_results[0].block_public_policy,
      aws_s3_bucket_public_access_block.athena_results[0].ignore_public_acls,
      aws_s3_bucket_public_access_block.athena_results[0].restrict_public_buckets,
      aws_s3_bucket_ownership_controls.athena_results[0].rule[0].object_ownership == "BucketOwnerEnforced",
      one(aws_s3_bucket_server_side_encryption_configuration.athena_results[0].rule).apply_server_side_encryption_by_default[0].sse_algorithm == "AES256",
      aws_s3_bucket_lifecycle_configuration.athena_results[0].rule[0].expiration[0].days == 7,
      aws_s3_bucket_lifecycle_configuration.athena_results[0].rule[0].abort_incomplete_multipart_upload[0].days_after_initiation == 1,
    ])
    error_message = "The Athena results bucket should block public access and expire disposable query results"
  }

  assert {
    condition = alltrue([
      jsondecode(data.aws_iam_policy_document.athena_results[0].json).Statement[0].Effect == "Deny",
      jsondecode(data.aws_iam_policy_document.athena_results[0].json).Statement[0].Condition.Bool["aws:SecureTransport"] == "false",
      toset(jsondecode(data.aws_iam_policy_document.athena_results[0].json).Statement[0].Resource) == toset([
        "arn:aws:s3:::github-audit-log-athena-20261121000000000000001",
        "arn:aws:s3:::github-audit-log-athena-20261121000000000000001/*",
      ]),
      aws_s3_bucket.athena_results[0].tags["Environment"] == "test",
      aws_glue_catalog_database.audit_log[0].tags["Environment"] == "test",
      aws_athena_workgroup.audit_log[0].tags["Environment"] == "test",
      length(jsondecode(data.aws_iam_policy_document.audit_log.json).Statement) == 1,
      jsondecode(data.aws_iam_policy_document.audit_log.json).Statement[0].Action == "s3:PutObject",
    ])
    error_message = "Athena resources should be tagged without granting GitHub read access or allowing insecure results access"
  }
}

run "athena_saved_queries_are_scoped_and_pruned" {
  variables {
    athena_database_name = "custom_audit"
    enable_athena        = true
    enterprise_slug      = "unfunco"
  }

  command = plan

  assert {
    condition = alltrue([
      for query in aws_athena_named_query.audit_log :
      query.database == "custom_audit" && query.workgroup == "github-audit-log" &&
      strcontains(query.query, "FROM \"custom_audit\".\"events\"") &&
      strcontains(query.query, "\"year\" = date_format(current_date") &&
      strcontains(query.query, "\"month\" = date_format(current_date") &&
      strcontains(query.query, "\"day\" BETWEEN CASE")
    ])
    error_message = "Saved queries should use the configured database and prune to recent date partitions"
  }

  assert {
    condition = alltrue([
      strcontains(aws_athena_named_query.audit_log["recent_events"].query, "ORDER BY event_timestamp DESC"),
      strcontains(aws_athena_named_query.audit_log["actions_by_actor_and_repository"].query, "GROUP BY action, actor, org, repo"),
      strcontains(aws_athena_named_query.audit_log["actions_by_actor_and_repository"].query, "count(DISTINCT document_id) AS event_count"),
      strcontains(aws_athena_named_query.audit_log["actions_by_actor_and_repository"].query, "count(*) AS deliveries"),
      strcontains(aws_athena_named_query.audit_log["actions_by_actor_and_repository"].query, "count_if(document_id IS NULL) AS missing_document_ids"),
      strcontains(aws_athena_named_query.audit_log["workflow_failures"].query, "workflows.completed_%"),
      strcontains(aws_athena_named_query.audit_log["stream_health"].query, "audit_log_streaming.check"),
      strcontains(aws_athena_named_query.audit_log["data_quality"].query, "count(DISTINCT document_id) AS unique_events"),
      strcontains(aws_athena_named_query.audit_log["data_quality"].query, "count_if(event_timestamp IS NULL) AS missing_timestamps"),
      strcontains(aws_athena_named_query.audit_log["data_quality"].query, "count_if(action IS NULL) AS missing_actions"),
      strcontains(aws_athena_named_query.audit_log["data_quality"].query, "AND NOT ("),
      !strcontains(aws_athena_named_query.audit_log["data_quality"].query, "event_timestamp >="),
      strcontains(aws_athena_named_query.audit_log["recent_events"].query, "event_timestamp >= CAST(to_unixtime(current_timestamp - INTERVAL '7' DAY) * 1000 AS bigint)"),
    ])
    error_message = "Saved queries should cover recent events, unique actions, workflow failures, stream health and data quality"
  }
}

run "athena_settings_can_be_customized" {
  variables {
    athena_bytes_scanned_cutoff_per_query = null
    athena_database_name                  = "custom_audit"
    athena_partition_start_year           = 2026
    athena_query_results_bucket_name      = "custom-audit-athena-results"
    athena_query_results_kms_key_arn      = "arn:aws:kms:eu-west-1:123456789012:key/1234abcd-12ab-34cd-56ef-1234567890ab"
    athena_query_results_retention_days   = 30
    athena_workgroup_name                 = "custom-audit"
    enable_athena                         = true
    enterprise_slug                       = "unfunco"
  }

  command = plan

  assert {
    condition = alltrue([
      aws_glue_catalog_database.audit_log[0].name == "custom_audit",
      aws_glue_catalog_table.audit_log[0].parameters["projection.year.range"] == "2026,2100",
      aws_athena_workgroup.audit_log[0].name == "custom-audit",
      aws_athena_workgroup.audit_log[0].configuration[0].bytes_scanned_cutoff_per_query == null,
      aws_athena_workgroup.audit_log[0].configuration[0].result_configuration[0].encryption_configuration[0].encryption_option == "SSE_KMS",
      aws_athena_workgroup.audit_log[0].configuration[0].result_configuration[0].encryption_configuration[0].kms_key_arn == "arn:aws:kms:eu-west-1:123456789012:key/1234abcd-12ab-34cd-56ef-1234567890ab",
      one(aws_s3_bucket_server_side_encryption_configuration.athena_results[0].rule).apply_server_side_encryption_by_default[0].sse_algorithm == "aws:kms",
      one(aws_s3_bucket_server_side_encryption_configuration.athena_results[0].rule).bucket_key_enabled,
      aws_s3_bucket_lifecycle_configuration.athena_results[0].rule[0].expiration[0].days == 30,
    ])
    error_message = "Athena names, start year, cutoff, result retention and KMS encryption should be configurable"
  }
}

run "athena_rejects_invalid_database_names" {
  variables {
    athena_database_name = "invalid-name"
    enterprise_slug      = "unfunco"
  }

  command         = plan
  expect_failures = [var.athena_database_name]
}

run "athena_rejects_invalid_workgroup_names" {
  variables {
    athena_workgroup_name = "invalid name"
    enterprise_slug       = "unfunco"
  }

  command         = plan
  expect_failures = [var.athena_workgroup_name]
}

run "athena_rejects_small_scan_cutoffs" {
  variables {
    athena_bytes_scanned_cutoff_per_query = 10000000
    enterprise_slug                       = "unfunco"
  }

  command         = plan
  expect_failures = [var.athena_bytes_scanned_cutoff_per_query]
}

run "athena_accepts_minimum_scan_cutoff" {
  variables {
    athena_bytes_scanned_cutoff_per_query = 10485760
    enable_athena                         = true
    enterprise_slug                       = "unfunco"
  }

  command = plan

  assert {
    condition     = aws_athena_workgroup.audit_log[0].configuration[0].bytes_scanned_cutoff_per_query == 10485760
    error_message = "Athena should accept exactly 10 MiB as the provider minimum"
  }
}

run "athena_rejects_cutoffs_below_provider_minimum" {
  variables {
    athena_bytes_scanned_cutoff_per_query = 10485759
    enterprise_slug                       = "unfunco"
  }

  command         = plan
  expect_failures = [var.athena_bytes_scanned_cutoff_per_query]
}

run "athena_rejects_fractional_scan_cutoffs" {
  variables {
    athena_bytes_scanned_cutoff_per_query = 10485760.5
    enterprise_slug                       = "unfunco"
  }

  command         = plan
  expect_failures = [var.athena_bytes_scanned_cutoff_per_query]
}

run "athena_rejects_invalid_result_bucket_names" {
  variables {
    athena_query_results_bucket_name = "Invalid_Bucket"
    enterprise_slug                  = "unfunco"
  }

  command         = plan
  expect_failures = [var.athena_query_results_bucket_name]
}

run "athena_rejects_archive_as_results_bucket" {
  variables {
    athena_query_results_bucket_name = "same-bucket"
    enterprise_slug                  = "unfunco"
    s3_bucket_name                   = "same-bucket"
  }

  command         = plan
  expect_failures = [var.athena_query_results_bucket_name]
}

run "athena_rejects_invalid_result_key" {
  variables {
    athena_query_results_kms_key_arn = "alias/audit-log"
    enterprise_slug                  = "unfunco"
  }

  command         = plan
  expect_failures = [var.athena_query_results_kms_key_arn]
}

run "athena_rejects_invalid_partition_start_year" {
  variables {
    athena_partition_start_year = 1999
    enterprise_slug             = "unfunco"
  }

  command         = plan
  expect_failures = [var.athena_partition_start_year]
}

run "athena_rejects_invalid_result_retention" {
  variables {
    athena_query_results_retention_days = 0
    enterprise_slug                     = "unfunco"
  }

  command         = plan
  expect_failures = [var.athena_query_results_retention_days]
}
