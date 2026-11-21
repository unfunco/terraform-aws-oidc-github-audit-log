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
