// SPDX-FileCopyrightText: 2026 Daniel Morris <daniel@honestempire.com>
// SPDX-License-Identifier: MIT

variable "create" {
  default     = true
  description = "Enable/disable the creation of all resources."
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
    condition     = !var.create || (var.enterprise_slug != "") != (var.github_enterprise_subdomain != "")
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

variable "tags" {
  default     = {}
  description = "Tags to be applied to all applicable resources."
  type        = map(string)
}
