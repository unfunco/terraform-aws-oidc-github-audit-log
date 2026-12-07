# Complete example

The following example creates everything GitHub needs to stream an enterprise
audit log to S3 with OpenID Connect: the OIDC provider, an S3 bucket, and an
IAM role called `GitHubAuditLog` that can only write objects to that bucket.

Set exactly one of `enterprise_slug`, for an enterprise on github.com, or
`github_enterprise_subdomain`, for an enterprise on GHE.com with data residency.

```sh
terraform init
terraform apply -var enterprise_slug=acme
```

The outputs are the three values GitHub asks for when configuring the stream.

Every object GitHub writes is retained by S3 Object Lock, for 365 days in
compliance mode unless told otherwise, and compliance mode cannot be undone:
once GitHub has written to the bucket it cannot be emptied or destroyed until
that retention has ended. To try the example and be able to remove it again,
use governance mode and a short retention.

```sh
terraform apply \
  -var enterprise_slug=acme \
  -var s3_object_lock_mode=GOVERNANCE \
  -var s3_object_lock_retention_days=1
```
