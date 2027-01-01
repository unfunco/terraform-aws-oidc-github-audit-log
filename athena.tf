// SPDX-FileCopyrightText: 2026 Daniel Morris <daniel@honestempire.com>
// SPDX-License-Identifier: MIT

locals {
  athena_results_bucket_arn = var.enable_athena ? aws_s3_bucket.athena_results[0].arn : null
  athena_table_name         = "events"

  athena_columns = {
    event_timestamp               = "bigint"
    document_id                   = "string"
    action                        = "string"
    actor                         = "string"
    actor_id                      = "bigint"
    actor_is_agent                = "boolean"
    actor_is_bot                  = "boolean"
    actor_location                = "struct<country_code:string>"
    business                      = "string"
    business_id                   = "bigint"
    created_at                    = "bigint"
    org                           = "string"
    org_id                        = "bigint"
    repo                          = "string"
    repo_id                       = "bigint"
    repository                    = "string"
    repository_id                 = "bigint"
    repository_public             = "boolean"
    public_repo                   = "boolean"
    operation_type                = "string"
    user                          = "string"
    user_id                       = "bigint"
    user_agent                    = "string"
    request_id                    = "string"
    event                         = "string"
    name                          = "string"
    head_branch                   = "string"
    head_sha                      = "string"
    conclusion                    = "string"
    started_at                    = "string"
    completed_at                  = "string"
    workflow_id                   = "bigint"
    workflow_run_id               = "bigint"
    run_attempt                   = "int"
    run_number                    = "bigint"
    job_name                      = "string"
    job_workflow_ref              = "string"
    environment_name              = "string"
    is_hosted_runner              = "boolean"
    runner_name                   = "string"
    runner_group_name             = "string"
    runner_labels                 = "array<string>"
    calling_workflow_refs         = "array<string>"
    calling_workflow_shas         = "array<string>"
    pull_request_id               = "bigint"
    pull_request_title            = "string"
    pull_request_url              = "string"
    review_id                     = "bigint"
    transport_protocol_name       = "string"
    audit_log_stream_id           = "bigint"
    audit_log_stream_result       = "string"
    audit_log_stream_sink_details = "string"
  }

  athena_partitions = {
    year  = { range = format("%s,2100", var.athena_partition_start_year), digits = 4 }
    month = { range = "01,12", digits = 2 }
    day   = { range = "01,31", digits = 2 }
    hour  = { range = "00,23", digits = 2 }
  }

  # The two branches cover month and year boundaries without scanning every
  # projected partition. The timestamp condition removes out-of-range events.
  athena_recent_partition_filter = <<-SQL
    (
      (
        "year" = date_format(current_date, '%Y')
        AND "month" = date_format(current_date, '%m')
        AND "day" BETWEEN CASE
          WHEN date_format(current_date, '%Y-%m') = date_format(current_date - INTERVAL '7' DAY, '%Y-%m')
          THEN date_format(current_date - INTERVAL '7' DAY, '%d')
          ELSE '01'
        END AND date_format(current_date, '%d')
      )
      OR (
        date_format(current_date - INTERVAL '7' DAY, '%Y-%m') <> date_format(current_date, '%Y-%m')
        AND "year" = date_format(current_date - INTERVAL '7' DAY, '%Y')
        AND "month" = date_format(current_date - INTERVAL '7' DAY, '%m')
        AND "day" >= date_format(current_date - INTERVAL '7' DAY, '%d')
      )
    )
  SQL

  athena_recent_event_filter = "event_timestamp >= CAST(to_unixtime(current_timestamp - INTERVAL '7' DAY) * 1000 AS bigint)"

  athena_queries = {
    recent_events = {
      name        = "github-audit-log-recent-events"
      description = "Recent audit events, with their actor, action and repository."
      query       = <<-SQL
        SELECT
          from_unixtime(event_timestamp / 1000.0) AS event_time,
          action, actor, org, repo, operation_type, document_id
        FROM "${var.athena_database_name}"."${local.athena_table_name}"
        WHERE ${local.athena_recent_partition_filter}
          AND ${local.athena_recent_event_filter}
        ORDER BY event_timestamp DESC
        LIMIT 100
      SQL
    }

    actions_by_actor_and_repository = {
      name        = "github-audit-log-actions-by-actor-and-repository"
      description = "Count unique recent audit actions by actor and repository, excluding stream health checks."
      query       = <<-SQL
        SELECT action, actor, org, repo,
          count(DISTINCT document_id) AS event_count,
          count(*) AS deliveries,
          count_if(document_id IS NULL) AS missing_document_ids
        FROM "${var.athena_database_name}"."${local.athena_table_name}"
        WHERE ${local.athena_recent_partition_filter}
          AND ${local.athena_recent_event_filter}
          AND action <> 'audit_log_streaming.check'
        GROUP BY action, actor, org, repo
        ORDER BY event_count DESC
        LIMIT 100
      SQL
    }

    data_quality = {
      name        = "github-audit-log-data-quality"
      description = "Compare deliveries and unique event IDs and detect missing required fields."
      query       = <<-SQL
        SELECT
          count(*) AS deliveries,
          count(DISTINCT document_id) AS unique_events,
          count_if(document_id IS NULL) AS missing_document_ids,
          count_if(event_timestamp IS NULL) AS missing_timestamps,
          count_if(action IS NULL) AS missing_actions
        FROM "${var.athena_database_name}"."${local.athena_table_name}"
        WHERE ${local.athena_recent_partition_filter}
          AND NOT (
            "year" = date_format(current_date - INTERVAL '7' DAY, '%Y')
            AND "month" = date_format(current_date - INTERVAL '7' DAY, '%m')
            AND "day" = date_format(current_date - INTERVAL '7' DAY, '%d')
          )
      SQL
    }

    workflow_failures = {
      name        = "github-audit-log-workflow-failures"
      description = "Recent failed, timed out, cancelled or action-required GitHub workflow runs and jobs."
      query       = <<-SQL
        SELECT
          from_unixtime(event_timestamp / 1000.0) AS event_time,
          action, conclusion, repo, name, head_branch, workflow_run_id, run_attempt, job_name, document_id
        FROM "${var.athena_database_name}"."${local.athena_table_name}"
        WHERE ${local.athena_recent_partition_filter}
          AND ${local.athena_recent_event_filter}
          AND action LIKE 'workflows.completed_%'
          AND conclusion IN ('failure', 'timed_out', 'cancelled', 'action_required')
        ORDER BY event_timestamp DESC
        LIMIT 100
      SQL
    }

    stream_health = {
      name        = "github-audit-log-stream-health"
      description = "Recent GitHub audit log streaming health checks and their results."
      query       = <<-SQL
        SELECT
          from_unixtime(event_timestamp / 1000.0) AS event_time,
          audit_log_stream_id, audit_log_stream_result, document_id
        FROM "${var.athena_database_name}"."${local.athena_table_name}"
        WHERE ${local.athena_recent_partition_filter}
          AND ${local.athena_recent_event_filter}
          AND action = 'audit_log_streaming.check'
        ORDER BY event_timestamp DESC
        LIMIT 100
      SQL
    }
  }
}

resource "aws_s3_bucket" "athena_results" {
  count = var.enable_athena ? 1 : 0

  bucket        = var.athena_query_results_bucket_name
  bucket_prefix = var.athena_query_results_bucket_name == null ? "github-audit-log-athena-" : null
  force_destroy = true
  tags          = var.tags
}

resource "aws_s3_bucket_public_access_block" "athena_results" {
  count = var.enable_athena ? 1 : 0

  block_public_acls       = true
  block_public_policy     = true
  bucket                  = aws_s3_bucket.athena_results[0].id
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_policy" "athena_results" {
  count = var.enable_athena ? 1 : 0

  bucket = aws_s3_bucket.athena_results[0].id
  policy = data.aws_iam_policy_document.athena_results[0].json

  depends_on = [aws_s3_bucket_public_access_block.athena_results]
}

resource "aws_s3_bucket_ownership_controls" "athena_results" {
  count = var.enable_athena ? 1 : 0

  bucket = aws_s3_bucket.athena_results[0].id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }

  depends_on = [aws_s3_bucket_policy.athena_results]
}

resource "aws_s3_bucket_server_side_encryption_configuration" "athena_results" {
  count = var.enable_athena ? 1 : 0

  bucket = aws_s3_bucket.athena_results[0].id

  rule {
    bucket_key_enabled = var.athena_query_results_kms_key_arn != null

    apply_server_side_encryption_by_default {
      kms_master_key_id = var.athena_query_results_kms_key_arn
      sse_algorithm     = var.athena_query_results_kms_key_arn != null ? "aws:kms" : "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "athena_results" {
  count = var.enable_athena ? 1 : 0

  bucket = aws_s3_bucket.athena_results[0].id

  rule {
    id     = "ExpireQueryResults"
    status = "Enabled"

    filter {
      prefix = ""
    }

    expiration {
      days = var.athena_query_results_retention_days
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
}

resource "aws_glue_catalog_database" "audit_log" {
  count = var.enable_athena ? 1 : 0

  description = "GitHub enterprise audit log events streamed to S3."
  name        = var.athena_database_name
  tags        = var.tags
}

resource "aws_glue_catalog_table" "audit_log" {
  count = var.enable_athena ? 1 : 0

  database_name = aws_glue_catalog_database.audit_log[0].name
  description   = "GitHub audit and Git events, partitioned by UTC year, month, day and hour."
  name          = local.athena_table_name
  table_type    = "EXTERNAL_TABLE"

  parameters = merge({
    "EXTERNAL"                  = "TRUE"
    "classification"            = "json"
    "compressionType"           = "gzip"
    "projection.enabled"        = "true"
    "storage.location.template" = format("s3://%s/$${year}/$${month}/$${day}/$${hour}/", aws_s3_bucket.audit_log.bucket)
    }, {
    for key, value in local.athena_partitions : "projection.${key}.type" => "integer"
    }, {
    for key, value in local.athena_partitions : "projection.${key}.range" => value.range
    }, {
    for key, value in local.athena_partitions : "projection.${key}.digits" => tostring(value.digits)
  })

  dynamic "partition_keys" {
    for_each = ["year", "month", "day", "hour"]

    content {
      name = partition_keys.value
      type = "string"
    }
  }

  storage_descriptor {
    compressed                = true
    input_format              = "com.amazon.ionhiveserde.formats.IonInputFormat"
    location                  = format("s3://%s/", aws_s3_bucket.audit_log.bucket)
    output_format             = "com.amazon.ionhiveserde.formats.IonOutputFormat"
    stored_as_sub_directories = true

    dynamic "columns" {
      for_each = local.athena_columns

      content {
        name = columns.key
        type = columns.value
      }
    }

    ser_de_info {
      name                  = "github-audit-log-json"
      serialization_library = "com.amazon.ionhiveserde.IonHiveSerDe"

      parameters = {
        "ion.path_extractor.case_sensitive"  = "true"
        "ion.document_id.path_extractor"     = "(\"_document_id\")"
        "ion.event_timestamp.path_extractor" = "(\"@timestamp\")"
      }
    }
  }
}

resource "aws_athena_workgroup" "audit_log" {
  count = var.enable_athena ? 1 : 0

  description   = "Queries GitHub enterprise audit logs streamed to S3."
  force_destroy = true
  name          = var.athena_workgroup_name
  state         = "ENABLED"
  tags          = var.tags

  configuration {
    bytes_scanned_cutoff_per_query     = var.athena_bytes_scanned_cutoff_per_query
    enforce_workgroup_configuration    = true
    publish_cloudwatch_metrics_enabled = true

    result_configuration {
      output_location = format("s3://%s/", aws_s3_bucket.athena_results[0].bucket)

      encryption_configuration {
        encryption_option = var.athena_query_results_kms_key_arn == null ? "SSE_S3" : "SSE_KMS"
        kms_key_arn       = var.athena_query_results_kms_key_arn
      }
    }
  }

  depends_on = [
    aws_s3_bucket_lifecycle_configuration.athena_results,
    aws_s3_bucket_ownership_controls.athena_results,
    aws_s3_bucket_server_side_encryption_configuration.athena_results,
  ]
}

resource "aws_athena_named_query" "audit_log" {
  for_each = var.enable_athena ? local.athena_queries : {}

  database    = aws_glue_catalog_database.audit_log[0].name
  description = each.value.description
  name        = each.value.name
  query       = each.value.query
  workgroup   = aws_athena_workgroup.audit_log[0].name

  depends_on = [aws_glue_catalog_table.audit_log]
}
