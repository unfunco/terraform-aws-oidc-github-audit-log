// SPDX-FileCopyrightText: 2026 Daniel Morris <daniel@honestempire.com>
// SPDX-License-Identifier: MIT

variable "athena_bytes_scanned_cutoff_per_query" {
  default     = 10737418240
  description = "Maximum bytes scanned per Athena query (10 GiB by default). Set to null to disable the limit. This is not a spending cap."
  type        = number

  validation {
    condition     = var.athena_bytes_scanned_cutoff_per_query == null ? true : (var.athena_bytes_scanned_cutoff_per_query >= 10485760 && floor(var.athena_bytes_scanned_cutoff_per_query) == var.athena_bytes_scanned_cutoff_per_query)
    error_message = "The Athena bytes scanned cutoff must be null or a whole number of at least 10485760 bytes (10 MiB)."
  }
}

variable "athena_database_name" {
  default     = "github_audit_log"
  description = "Name of the Glue database created for Athena. Must be unique within the account and region."
  nullable    = false
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9_]{1,255}$", var.athena_database_name))
    error_message = "The Athena database name must be 1-255 lowercase letters, numbers or underscores."
  }
}

variable "athena_partition_start_year" {
  default     = 2026
  description = "First year Athena projects for GitHub audit log partitions. Set to the first year of your stream to avoid projecting unnecessary years."
  nullable    = false
  type        = number

  validation {
    condition     = var.athena_partition_start_year >= 2000 && var.athena_partition_start_year <= 2099 && floor(var.athena_partition_start_year) == var.athena_partition_start_year
    error_message = "The Athena partition start year must be a whole number between 2000 and 2099."
  }
}

variable "athena_query_results_bucket_name" {
  default     = null
  description = "Name of the dedicated, disposable S3 bucket for Athena query results. Leave unset for a unique name beginning with github-audit-log-athena-."
  type        = string

  validation {
    condition     = var.athena_query_results_bucket_name == null || can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.athena_query_results_bucket_name))
    error_message = "The Athena results bucket name must be 3-63 characters of lowercase letters, numbers, hyphens and full stops, beginning and ending with a letter or number."
  }

  validation {
    condition     = var.athena_query_results_bucket_name == null || var.athena_query_results_bucket_name != var.s3_bucket_name
    error_message = "The Athena query results bucket must not be the audit log bucket."
  }
}

variable "athena_query_results_kms_key_arn" {
  default     = null
  description = "Optional KMS key ARN to encrypt Athena query results. Leave unset to use S3-managed encryption. This is separate from the audit log KMS key."
  type        = string

  validation {
    condition     = var.athena_query_results_kms_key_arn == null || can(regex("^arn:[a-z0-9-]+:kms:[a-z0-9-]+:[0-9]{12}:key/[A-Za-z0-9-]+$", var.athena_query_results_kms_key_arn))
    error_message = "The Athena results KMS key must be given as a key ARN, not as a key ID or an alias."
  }
}

variable "athena_query_results_retention_days" {
  default     = 7
  description = "Number of days to retain Athena query results, not the source audit log. The dedicated results bucket is emptied when destroyed."
  nullable    = false
  type        = number

  validation {
    condition     = var.athena_query_results_retention_days >= 1 && var.athena_query_results_retention_days <= 36500 && floor(var.athena_query_results_retention_days) == var.athena_query_results_retention_days
    error_message = "The Athena query results retention must be a whole number of days between 1 and 36500."
  }
}

variable "athena_workgroup_name" {
  default     = "github-audit-log"
  description = "Name of the dedicated Athena workgroup. Must be unique within the account and region."
  nullable    = false
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]{1,128}$", var.athena_workgroup_name))
    error_message = "The Athena workgroup name must be 1-128 letters, numbers, underscores, full stops or hyphens."
  }
}

variable "enable_athena" {
  default     = false
  description = "Create a Glue database and table, a dedicated Athena workgroup and results bucket, and saved queries for the audit log. The GitHub IAM role remains write-only."
  nullable    = false
  type        = bool
}

variable "enterprise_slug" {
  default     = ""
  description = "Slug of the GitHub enterprise on github.com whose audit log will be streamed (e.g. acme for github.com/enterprises/acme). Case-sensitive. Leave empty when using github_enterprise_subdomain."
  nullable    = false
  type        = string

  validation {
    condition     = var.enterprise_slug == "" || can(regex("^[A-Za-z0-9_.-]+$", var.enterprise_slug))
    error_message = "The enterprise slug must be empty or contain only letters, numbers, hyphens, underscores and full stops. Provide only the slug, not a URL."
  }

  validation {
    condition     = (var.enterprise_slug != "") != (var.github_enterprise_subdomain != "")
    error_message = "Exactly one of enterprise_slug or github_enterprise_subdomain must be set."
  }
}

variable "github_enterprise_subdomain" {
  default     = ""
  description = "GitHub Enterprise Cloud data residency subdomain (e.g. acme for acme.ghe.com). Leave empty to use github.com."
  nullable    = false
  type        = string

  validation {
    condition     = var.github_enterprise_subdomain == "" || can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", var.github_enterprise_subdomain))
    error_message = "The GitHub Enterprise subdomain must be empty or a lowercase DNS label of 1-63 characters, with no leading or trailing hyphens. Provide only the subdomain, not a URL or a .ghe.com hostname."
  }
}

variable "iam_role_name" {
  default     = "GitHubAuditLog"
  description = "The name of the IAM role to be created and made assumable by GitHub audit log streaming."
  type        = string
}

variable "s3_bucket_name" {
  default     = null
  description = "The name of the S3 bucket to be created to receive the audit log. Conflicts with s3_bucket_prefix. Leave both unset for a unique name beginning with github-audit-log-."
  type        = string

  validation {
    condition     = var.s3_bucket_name == null || can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.s3_bucket_name))
    error_message = "The S3 bucket name must be 3-63 characters of lowercase letters, numbers, hyphens and full stops, beginning and ending with a letter or number."
  }

  validation {
    condition     = var.s3_bucket_name == null || var.s3_bucket_prefix == null
    error_message = "Only one of s3_bucket_name or s3_bucket_prefix can be set."
  }
}

variable "s3_bucket_prefix" {
  default     = null
  description = "Creates a unique name for the S3 bucket beginning with the given prefix. Conflicts with s3_bucket_name."
  type        = string

  validation {
    condition     = var.s3_bucket_prefix == null || can(regex("^[a-z0-9][a-z0-9.-]{0,36}$", var.s3_bucket_prefix))
    error_message = "The S3 bucket prefix must be 1-37 characters of lowercase letters, numbers, hyphens and full stops, beginning with a letter or number."
  }
}

variable "s3_kms_key_arn" {
  default     = null
  description = "The ARN of a KMS key to encrypt the audit log with, the IAM role is allowed to generate data keys from it. Leave unset to encrypt with keys managed by S3."
  type        = string

  validation {
    condition     = var.s3_kms_key_arn == null || can(regex("^arn:[a-z0-9-]+:kms:[a-z0-9-]+:[0-9]{12}:key/[A-Za-z0-9-]+$", var.s3_kms_key_arn))
    error_message = "The KMS key must be given as a key ARN, not as a key ID or an alias."
  }
}

variable "s3_object_lock_mode" {
  default     = "COMPLIANCE"
  description = "The Object Lock retention mode for objects written to the S3 bucket. In COMPLIANCE mode nobody, not even the root user, can delete or overwrite an object version before its retention ends. In GOVERNANCE mode principals allowed s3:BypassGovernanceRetention can."
  nullable    = false
  type        = string

  validation {
    condition     = contains(["COMPLIANCE", "GOVERNANCE"], var.s3_object_lock_mode)
    error_message = "The Object Lock mode must be COMPLIANCE or GOVERNANCE."
  }
}

variable "s3_object_lock_retention_days" {
  default     = 365
  description = "The number of days Object Lock retains each object written to the S3 bucket. In COMPLIANCE mode the retention of an object that has been written cannot be shortened or removed."
  nullable    = false
  type        = number

  validation {
    condition     = var.s3_object_lock_retention_days >= 1 && var.s3_object_lock_retention_days <= 36500 && floor(var.s3_object_lock_retention_days) == var.s3_object_lock_retention_days
    error_message = "The Object Lock retention must be a whole number of days between 1 and 36500."
  }
}

variable "tags" {
  default     = {}
  description = "Tags to be applied to all applicable resources."
  type        = map(string)
}
