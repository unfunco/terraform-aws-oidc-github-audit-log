// SPDX-FileCopyrightText: 2026 Daniel Morris <daniel@honestempire.com>
// SPDX-License-Identifier: MIT

variable "enable_athena" {
  default     = false
  description = "Create Glue and Athena resources to query the GitHub audit log."
  type        = bool
}

variable "enterprise_slug" {
  default     = ""
  description = "Slug of the GitHub enterprise on github.com whose audit log will be streamed."
  type        = string
}

variable "github_enterprise_subdomain" {
  default     = ""
  description = "GitHub Enterprise Cloud data residency subdomain, used instead of enterprise_slug."
  type        = string
}

variable "s3_object_lock_mode" {
  default     = "COMPLIANCE"
  description = "The Object Lock retention mode for objects written to the S3 bucket, COMPLIANCE or GOVERNANCE."
  type        = string
}

variable "s3_object_lock_retention_days" {
  default     = 365
  description = "The number of days Object Lock retains each object written to the S3 bucket."
  type        = number
}

variable "tags" {
  default     = {}
  description = "Tags to be applied to all applicable resources."
  type        = map(string)
}
