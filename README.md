# AWS GitHub Audit Log OIDC Terraform Module

[![CI](https://github.com/unfunco/terraform-aws-oidc-github-audit-log/actions/workflows/ci.yaml/badge.svg)](https://github.com/unfunco/terraform-aws-oidc-github-audit-log/actions/workflows/ci.yaml)
[![Terraform Registry](https://img.shields.io/badge/Terraform%20Registry-unfunco%2Foidc--github--audit--log-blue?logo=terraform)](https://registry.terraform.io/modules/unfunco/oidc-github-audit-log/aws)
[![License: MIT](https://img.shields.io/badge/License-MIT-purple.svg)](LICENSE.md)

Terraform module to configure GitHub as an OpenID Connect (OIDC) identity
provider in AWS for enterprise audit log streaming, allowing GitHub to stream
an enterprise audit log to an S3 bucket by assuming an IAM role with
short-lived credentials, with no long-lived AWS access keys stored in GitHub.

This is the sister module to [unfunco/oidc-github], which does the same for
GitHub Actions.

## Getting started

### Requirements

- [Terraform] 1.9+
- A GitHub Enterprise Cloud account, on github.com or on GHE.com with data
  residency, and an enterprise owner to configure the stream

### Installation and usage

The following snippet shows the minimum required configuration to create
everything GitHub needs to stream the audit log of an enterprise on github.com:
the OIDC provider, an S3 bucket, and an IAM role that can only write objects to
that bucket.

<!-- x-release-please-start-version -->

```terraform
module "oidc_github_audit_log" {
  source  = "unfunco/oidc-github-audit-log/aws"
  version = "0.1.0"

  enterprise_slug = "acme"
}
```

<!-- x-release-please-end -->

The `enterprise_slug` is the name in the URL of your enterprise, for example
`acme` for `github.com/enterprises/acme`. It is case-sensitive, so use the same
case as GitHub does if it contains uppercase letters.

AWS allows a single OIDC provider for each issuer URL in an account, so the
module can be applied once per AWS account.

#### Configuring the stream

Applying the module is only one side of the configuration. An enterprise owner
must also configure the stream in GitHub, under **Settings**, **Audit log**,
**Log streaming**, by choosing **Configure stream**, **Amazon S3**, and then
**OpenID Connect** as the authentication method. The values GitHub asks for are
all outputs of the module.

| GitHub   | Output             |
|----------|--------------------|
| Region   | `s3_bucket_region` |
| Bucket   | `s3_bucket_name`   |
| ARN Role | `iam_role_arn`     |

Use **Check endpoint** to confirm that GitHub can write to the bucket before
saving. GitHub then writes gzipped JSON objects to the bucket under keys in the
format `YYYY/MM/DD/HH/MM/<uuid>.json.log.gz`.

#### Enterprise Cloud with data residency

For GitHub Enterprise Cloud with data residency, set
`github_enterprise_subdomain` to the label before `.ghe.com` (for example,
`acme` for `acme.ghe.com`) and leave `enterprise_slug` empty.

```terraform
module "oidc_github_audit_log" {
  source  = "unfunco/oidc-github-audit-log/aws"
  version = "0.1.0"

  github_enterprise_subdomain = "acme"
}
```

GitHub uses the same issuer for github.com and GHE.com, only the subject in the
trust policy of the IAM role differs, `https://acme.ghe.com` rather than
`https://github.com/acme`.

The audit log is streamed to the region of the S3 bucket, which is the region
of your AWS provider, and that can be outside the data residency region of your
enterprise.

<!-- BEGIN_TF_DOCS -->

### Resources

| Name                                                                                                                                                     | Type        |
|----------------------------------------------------------------------------------------------------------------------------------------------------------|-------------|
| [aws_iam_openid_connect_provider.github](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_openid_connect_provider)        | resource    |
| [aws_iam_role.github](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role)                                              | resource    |
| [aws_iam_role_policy.audit_log](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy)                             | resource    |
| [aws_s3_bucket.audit_log](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket)                                         | resource    |
| [aws_s3_bucket_public_access_block.audit_log](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block) | resource    |
| [aws_iam_policy_document.assume_role](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document)                | data source |
| [aws_iam_policy_document.audit_log](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document)                  | data source |

### Inputs

| Name                        | Description                                                                                                                                                                                   | Type          | Default            | Required |
|-----------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|---------------|--------------------|:--------:|
| create                      | Enable/disable the creation of all resources.                                                                                                                                                 | `bool`        | `true`             |    no    |
| enterprise_slug             | Slug of the GitHub enterprise on github.com whose audit log will be streamed (e.g. acme for github.com/enterprises/acme). Case-sensitive. Leave empty when using github_enterprise_subdomain. | `string`      | `""`               |    no    |
| github_enterprise_subdomain | GitHub Enterprise Cloud data residency subdomain (e.g. acme for acme.ghe.com). Leave empty to use github.com.                                                                                 | `string`      | `""`               |    no    |
| iam_role_name               | The name of the IAM role to be created and made assumable by GitHub audit log streaming.                                                                                                      | `string`      | `"GitHubAuditLog"` |    no    |
| tags                        | Tags to be applied to all applicable resources.                                                                                                                                               | `map(string)` | `{}`               |    no    |

### Outputs

| Name              | Description                                                                               |
|-------------------|-------------------------------------------------------------------------------------------|
| iam_role_arn      | The ARN of the IAM role, entered as the ARN role when configuring the stream in GitHub.   |
| iam_role_name     | The name of the IAM role.                                                                 |
| oidc_provider_arn | The ARN of the OIDC provider.                                                             |
| oidc_provider_url | The URL of the OIDC provider.                                                             |
| s3_bucket_arn     | The ARN of the S3 bucket that receives the audit log.                                     |
| s3_bucket_name    | The name of the S3 bucket, entered as the bucket when configuring the stream in GitHub.   |
| s3_bucket_region  | The region of the S3 bucket, entered as the region when configuring the stream in GitHub. |

<!-- END_TF_DOCS -->

### Releases

This repository uses [Release Please] to automate releases. When pull requests
with [conventional commit] messages are merged, Release Please will open or
update a pull request to bump the version and update the changelog. Once that
pull request is merged, a new release will be created.

## References

- [Streaming the audit log for your enterprise]
- [S3 audit log streaming with OpenID Connect expands to GHE.com]
- [Creating OpenID Connect (OIDC) identity providers]

## License

© 2026 [Daniel Morris]\
Made available under the terms of the [MIT License].

[conventional commit]: https://www.conventionalcommits.org
[creating openid connect (oidc) identity providers]: https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_providers_create_oidc.html
[daniel morris]: https://unfun.co
[mit license]: LICENSE.md
[release please]: https://github.com/googleapis/release-please
[s3 audit log streaming with openid connect expands to ghe.com]: https://github.blog/changelog/2026-11-19-s3-audit-log-streaming-with-openid-connect-expands-to-ghe-com/
[streaming the audit log for your enterprise]: https://docs.github.com/en/enterprise-cloud@latest/admin/monitoring-activity-in-your-enterprise/reviewing-audit-logs-for-your-enterprise/streaming-the-audit-log-for-your-enterprise#setting-up-streaming-to-s3-with-openid-connect
[terraform]: https://www.terraform.io
[unfunco/oidc-github]: https://github.com/unfunco/terraform-aws-oidc-github
