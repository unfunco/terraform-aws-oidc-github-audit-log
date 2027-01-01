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

- [Terraform] 1.12+
- A GitHub Enterprise Cloud account, on github.com or on GHE.com with data
  residency, and an enterprise owner to configure the stream

### Installation and usage

The following snippet shows the minimum required configuration to create
everything GitHub needs to stream the audit log of an enterprise on github.com:
the OIDC provider, an S3 bucket that retains what is written to it, and an IAM
role that can only write objects to that bucket.

<!-- x-release-please-start-version -->

```terraform
module "oidc_github_audit_log" {
  source  = "unfunco/oidc-github-audit-log/aws"
  version = "0.2.0"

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

An enterprise owner must configure the stream in GitHub, under **Settings**,
**Audit log**, **Log streaming**, by choosing **Configure stream**,
**Amazon S3**, and then **OpenID Connect** as the authentication method.
The values GitHub asks for are all outputs of the module.

| GitHub   | Output             |
| -------- | ------------------ |
| Region   | `s3_bucket_region` |
| Bucket   | `s3_bucket_name`   |
| ARN Role | `iam_role_arn`     |

Use **Check endpoint** to confirm that GitHub can write to the bucket before
saving. GitHub then writes gzipped JSON objects to the bucket under keys in the
format `YYYY/MM/DD/HH/MM/<uuid>.json.log.gz`.

#### Protecting the audit log

The bucket is created to be written once and read many times. It is versioned,
and [S3 Object Lock] retains every object GitHub writes, for 365 days in
compliance mode by default. Until the retention of an object has ended it cannot
be overwritten or deleted, not by GitHub, not by an administrator, and not by
the root user of the account. An overwrite or a delete only adds a new version
or a delete marker on top of the original, which stays where it was.

The bucket also blocks all public access, has access control lists disabled,
refuses requests that are not made over TLS, and is encrypted at rest, with keys
managed by S3 unless `s3_kms_key_arn` is set.

The retention can be changed with `s3_object_lock_mode` and
`s3_object_lock_retention_days`, and the bucket can be given an exact name with
`s3_bucket_name`, or a unique name beginning with `s3_bucket_prefix`, rather
than one beginning with `github-audit-log-`.

<!-- x-release-please-start-version -->

```terraform
module "oidc_github_audit_log" {
  source  = "unfunco/oidc-github-audit-log/aws"
  version = "0.2.0"

  enterprise_slug               = "acme"
  s3_bucket_name                = "acme-github-audit-log"
  s3_object_lock_retention_days = 2557
}
```

<!-- x-release-please-end -->

> [!WARNING]
> Compliance mode cannot be undone. The retention of an object that has been
> written cannot be shortened or removed, so the bucket cannot be emptied,
> destroyed or renamed until the retention of every object in it has ended.
> Set `s3_object_lock_mode` to `GOVERNANCE` and `s3_object_lock_retention_days`
> to `1` while you are trying the module out, principals that are allowed
> `s3:BypassGovernanceRetention` can then delete what GitHub has written.

A change to the retention only applies to objects written after it, the
retention of an object is fixed when it is written.

#### Querying GitHub audit logs with Athena

Set `enable_athena = true` on the module. It creates a Glue database
(`github_audit_log`) and external table (`events`), an Athena workgroup
(`github-audit-log`), a dedicated private S3 bucket for query results,
and five saved queries.

| Saved query                                        | Purpose                                                                |
| -------------------------------------------------- | ---------------------------------------------------------------------- |
| `github-audit-log-recent-events`                   | Recent events, actors and repositories                                 |
| `github-audit-log-actions-by-actor-and-repository` | Unique event counts and deliveries grouped by actor and repository     |
| `github-audit-log-workflow-failures`               | Failed, timed out, cancelled and action-required workflow runs or jobs |
| `github-audit-log-stream-health`                   | GitHub stream-health checks and their results                          |
| `github-audit-log-data-quality`                    | Deliveries, unique event IDs and missing required fields               |

#### Enterprise Cloud with data residency

For GitHub Enterprise Cloud with data residency, set
`github_enterprise_subdomain` to the label before `.ghe.com` (for example,
`acme` for `acme.ghe.com`) and leave `enterprise_slug` empty.

<!-- x-release-please-start-version -->

```terraform
module "oidc_github_audit_log" {
  source  = "unfunco/oidc-github-audit-log/aws"
  version = "0.2.0"

  github_enterprise_subdomain = "acme"
}
```

<!-- x-release-please-end -->

GitHub uses the same issuer for github.com and GHE.com, only the subject in the
trust policy of the IAM role differs, `https://acme.ghe.com` rather than
`https://github.com/acme`.

The audit log is streamed to the region of the S3 bucket, which is the region
of your AWS provider, and that can be outside the data residency region of your
enterprise.

<!-- BEGIN_TF_DOCS -->

### Resources

| Name                                                                                                                                                                                            | Type        |
| ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------- |
| [aws_athena_named_query.audit_log](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/athena_named_query)                                                              | resource    |
| [aws_athena_workgroup.audit_log](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/athena_workgroup)                                                                  | resource    |
| [aws_glue_catalog_database.audit_log](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/glue_catalog_database)                                                        | resource    |
| [aws_glue_catalog_table.audit_log](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/glue_catalog_table)                                                              | resource    |
| [aws_iam_openid_connect_provider.github](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_openid_connect_provider)                                               | resource    |
| [aws_iam_role.github](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role)                                                                                     | resource    |
| [aws_iam_role_policy.audit_log](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy)                                                                    | resource    |
| [aws_s3_bucket.athena_results](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket)                                                                           | resource    |
| [aws_s3_bucket.audit_log](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket)                                                                                | resource    |
| [aws_s3_bucket_lifecycle_configuration.athena_results](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_lifecycle_configuration)                           | resource    |
| [aws_s3_bucket_object_lock_configuration.audit_log](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_object_lock_configuration)                            | resource    |
| [aws_s3_bucket_ownership_controls.athena_results](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_ownership_controls)                                     | resource    |
| [aws_s3_bucket_ownership_controls.audit_log](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_ownership_controls)                                          | resource    |
| [aws_s3_bucket_policy.athena_results](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_policy)                                                             | resource    |
| [aws_s3_bucket_policy.audit_log](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_policy)                                                                  | resource    |
| [aws_s3_bucket_public_access_block.athena_results](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block)                                   | resource    |
| [aws_s3_bucket_public_access_block.audit_log](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block)                                        | resource    |
| [aws_s3_bucket_server_side_encryption_configuration.athena_results](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration) | resource    |
| [aws_s3_bucket_server_side_encryption_configuration.audit_log](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration)      | resource    |
| [aws_s3_bucket_versioning.audit_log](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_versioning)                                                          | resource    |
| [aws_iam_policy_document.assume_role](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document)                                                       | data source |
| [aws_iam_policy_document.athena_results](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document)                                                    | data source |
| [aws_iam_policy_document.audit_log](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document)                                                         | data source |
| [aws_iam_policy_document.s3_bucket](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document)                                                         | data source |

### Inputs

| Name                                       | Description                                                                                                                                                                                                                                                          | Type          | Default              | Required |
| ------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------- | -------------------- | :------: |
| athena\_bytes\_scanned\_cutoff\_per\_query | Maximum bytes scanned per Athena query (10 GiB by default). Set to null to disable the limit. This is not a spending cap.                                                                                                                                            | `number`      | `10737418240`        |    no    |
| athena\_database\_name                     | Name of the Glue database created for Athena. Must be unique within the account and region.                                                                                                                                                                          | `string`      | `"github_audit_log"` |    no    |
| athena\_partition\_start\_year             | First year Athena projects for GitHub audit log partitions. Set to the first year of your stream to avoid projecting unnecessary years.                                                                                                                              | `number`      | `2026`               |    no    |
| athena\_query\_results\_bucket\_name       | Name of the dedicated, disposable S3 bucket for Athena query results. Leave unset for a unique name beginning with github-audit-log-athena-.                                                                                                                         | `string`      | `null`               |    no    |
| athena\_query\_results\_kms\_key\_arn      | Optional KMS key ARN to encrypt Athena query results. Leave unset to use S3-managed encryption. This is separate from the audit log KMS key.                                                                                                                         | `string`      | `null`               |    no    |
| athena\_query\_results\_retention\_days    | Number of days to retain Athena query results, not the source audit log. The dedicated results bucket is emptied when destroyed.                                                                                                                                     | `number`      | `7`                  |    no    |
| athena\_workgroup\_name                    | Name of the dedicated Athena workgroup. Must be unique within the account and region.                                                                                                                                                                                | `string`      | `"github-audit-log"` |    no    |
| enable\_athena                             | Create a Glue database and table, a dedicated Athena workgroup and results bucket, and saved queries for the audit log. The GitHub IAM role remains write-only.                                                                                                      | `bool`        | `false`              |    no    |
| enterprise\_slug                           | Slug of the GitHub enterprise on github.com whose audit log will be streamed (e.g. acme for github.com/enterprises/acme). Case-sensitive. Leave empty when using github\_enterprise\_subdomain.                                                                      | `string`      | `""`                 |    no    |
| github\_enterprise\_subdomain              | GitHub Enterprise Cloud data residency subdomain (e.g. acme for acme.ghe.com). Leave empty to use github.com.                                                                                                                                                        | `string`      | `""`                 |    no    |
| iam\_role\_name                            | The name of the IAM role to be created and made assumable by GitHub audit log streaming.                                                                                                                                                                             | `string`      | `"GitHubAuditLog"`   |    no    |
| s3\_bucket\_name                           | The name of the S3 bucket to be created to receive the audit log. Conflicts with s3\_bucket\_prefix. Leave both unset for a unique name beginning with github-audit-log-.                                                                                            | `string`      | `null`               |    no    |
| s3\_bucket\_prefix                         | Creates a unique name for the S3 bucket beginning with the given prefix. Conflicts with s3\_bucket\_name.                                                                                                                                                            | `string`      | `null`               |    no    |
| s3\_kms\_key\_arn                          | The ARN of a KMS key to encrypt the audit log with, the IAM role is allowed to generate data keys from it. Leave unset to encrypt with keys managed by S3.                                                                                                           | `string`      | `null`               |    no    |
| s3\_object\_lock\_mode                     | The Object Lock retention mode for objects written to the S3 bucket. In COMPLIANCE mode nobody, not even the root user, can delete or overwrite an object version before its retention ends. In GOVERNANCE mode principals allowed s3:BypassGovernanceRetention can. | `string`      | `"COMPLIANCE"`       |    no    |
| s3\_object\_lock\_retention\_days          | The number of days Object Lock retains each object written to the S3 bucket. In COMPLIANCE mode the retention of an object that has been written cannot be shortened or removed.                                                                                     | `number`      | `365`                |    no    |
| tags                                       | Tags to be applied to all applicable resources.                                                                                                                                                                                                                      | `map(string)` | `{}`                 |    no    |

### Outputs

| Name                                 | Description                                                                               |
| ------------------------------------ | ----------------------------------------------------------------------------------------- |
| athena\_database\_name               | The Glue database to select in Athena, or null when Athena is disabled.                   |
| athena\_named\_query\_ids            | IDs of the saved Athena queries, keyed by purpose. Empty when Athena is disabled.         |
| athena\_query\_results\_bucket\_name | The private S3 bucket for Athena query results, or null when Athena is disabled.          |
| athena\_table\_name                  | The Glue table to query in Athena, or null when Athena is disabled.                       |
| athena\_workgroup\_name              | The Athena workgroup to select in the query editor, or null when Athena is disabled.      |
| iam\_role\_arn                       | The ARN of the IAM role, entered as the ARN role when configuring the stream in GitHub.   |
| iam\_role\_name                      | The name of the IAM role.                                                                 |
| oidc\_provider\_arn                  | The ARN of the OIDC provider.                                                             |
| oidc\_provider\_url                  | The URL of the OIDC provider.                                                             |
| s3\_bucket\_arn                      | The ARN of the S3 bucket that receives the audit log.                                     |
| s3\_bucket\_name                     | The name of the S3 bucket, entered as the bucket when configuring the stream in GitHub.   |
| s3\_bucket\_region                   | The region of the S3 bucket, entered as the region when configuring the stream in GitHub. |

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
- [Locking objects with Object Lock]

## License

© 2026 [Daniel Morris]\
Made available under the terms of the [MIT License].

[conventional commit]: https://www.conventionalcommits.org
[creating openid connect (oidc) identity providers]: https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_providers_create_oidc.html
[daniel morris]: https://unfun.co
[locking objects with object lock]: https://docs.aws.amazon.com/AmazonS3/latest/userguide/object-lock.html
[mit license]: LICENSE.md
[release please]: https://github.com/googleapis/release-please
[s3 audit log streaming with openid connect expands to ghe.com]: https://github.blog/changelog/2026-11-19-s3-audit-log-streaming-with-openid-connect-expands-to-ghe-com/
[s3 object lock]: https://docs.aws.amazon.com/AmazonS3/latest/userguide/object-lock.html
[streaming the audit log for your enterprise]: https://docs.github.com/en/enterprise-cloud@latest/admin/monitoring-activity-in-your-enterprise/reviewing-audit-logs-for-your-enterprise/streaming-the-audit-log-for-your-enterprise#setting-up-streaming-to-s3-with-openid-connect
[terraform]: https://www.terraform.io
[unfunco/oidc-github]: https://github.com/unfunco/terraform-aws-oidc-github
