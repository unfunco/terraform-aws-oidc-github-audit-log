// SPDX-FileCopyrightText: 2026 Daniel Morris <daniel@honestempire.com>
// SPDX-License-Identifier: MIT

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
