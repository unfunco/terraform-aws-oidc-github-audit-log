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
