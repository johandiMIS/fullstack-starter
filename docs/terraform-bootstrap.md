# Terraform bootstrap

Code lives in [`infra/terraform/bootstrap`](../infra/terraform/bootstrap).

Creates the S3 bucket that stores Terraform state for every environment in this repo.
Run it once per AWS account. After that, it rarely changes.

| | |
|---|---|
| Bucket | `fullstack-starter-bucket-774305588454` |
| Region | `ap-southeast-1` |
| Bootstrap state key | `bootstrap/terraform.tfstate` |
| Locking | S3-native lock file (`use_lockfile = true`), no DynamoDB table |

## What it creates

| Resource | Purpose |
|---|---|
| `aws_s3_bucket.tfstate` | The state bucket. `prevent_destroy` blocks accidental deletion |
| `aws_s3_bucket_versioning.tfstate` | Keeps previous state versions so a bad write can be rolled back |
| `aws_s3_bucket_server_side_encryption_configuration.tfstate` | Encrypts objects at rest (SSE-S3) |
| `aws_s3_bucket_public_access_block.tfstate` | Blocks every form of public access |
| `aws_s3_bucket_ownership_controls.tfstate` | Disables ACLs; access is controlled by IAM only |
| `aws_s3_bucket_policy.tfstate` | Denies any request not made over HTTPS |
| `aws_s3_bucket_lifecycle_configuration.tfstate` | Deletes old state versions after 30 days, keeping the 10 newest |
| `aws_iam_openid_connect_provider.github` | Lets GitHub Actions sign in to AWS with short-lived OIDC tokens, no stored keys |
| `aws_iam_role.tf_plan` | `fullstack-starter-tf-plan`: read-only plus state access, any branch or PR |
| `aws_iam_role.tf_apply` | `fullstack-starter-tf-apply`: can change infrastructure, `main` branch only |
| `aws_iam_policy.state_access` | `fullstack-starter-tf-state-access`: read/write state and lock files |

## Prerequisites

- Terraform >= 1.10
- AWS credentials for the target account: `aws sso login` (default profile).
  Check with `aws sts get-caller-identity`.

## First-time setup

The bucket must exist before Terraform can store state in it, so setup runs in two phases.

### 1. Create the bucket with local state

Temporarily rename `backend.tf` (for example to `backend.tf.off`) so Terraform keeps state on disk, then:

```powershell
cd infra/terraform/bootstrap
terraform init
terraform plan     # expect: 7 to add
terraform apply
```

### 2. Move the state into the bucket

Restore `backend.tf`. Backend blocks only accept literal values (no `var.`, `local.` or data sources), so the bucket name is written out:

```hcl
terraform {
  backend "s3" {
    bucket       = "fullstack-starter-bucket-774305588454"
    key          = "bootstrap/terraform.tfstate"
    region       = "ap-southeast-1"
    use_lockfile = true
    encrypt      = true
  }
}
```

```powershell
terraform init -migrate-state   # answer "yes" to copy the existing state
terraform state list            # should list the 7 resources
terraform plan                  # expect: No changes
Remove-Item terraform.tfstate, terraform.tfstate.backup
```

Delete the local state files only after `plan` reports no changes.

## Day-to-day use

Changes normally go through a PR: the `plan` job shows the diff, and merging to `main` applies it automatically (see [CI workflows](ci-workflows.md)). To plan or apply by hand:

```powershell
cd infra/terraform/bootstrap
terraform init     # on a fresh clone
terraform plan
terraform apply
```

## Using the bucket from other configurations

Each root module gets its own `key` in the same bucket:

```hcl
terraform {
  backend "s3" {
    bucket       = "fullstack-starter-bucket-774305588454"
    key          = "dev/terraform.tfstate"   # or prod/terraform.tfstate, etc.
    region       = "ap-southeast-1"
    use_lockfile = true
    encrypt      = true
  }
}
```

## GitHub Actions setup

After `terraform apply`, give the workflows the role ARNs. They are not secrets, so store them as **variables**.

On GitHub: repo → **Settings** → **Secrets and variables** → **Actions** → **Variables** tab → **New repository variable**. Add three:

| Name | Value | Source |
|---|---|---|
| `AWS_PLAN_ROLE_ARN` | `arn:aws:iam::774305588454:role/fullstack-starter-tf-plan` | `terraform output tf_plan_role_arn` |
| `AWS_APPLY_ROLE_ARN` | `arn:aws:iam::774305588454:role/fullstack-starter-tf-apply` | `terraform output tf_apply_role_arn` |
| `AWS_REGION` | `ap-southeast-1` | |

With the GitHub CLI instead:

```powershell
gh variable set AWS_PLAN_ROLE_ARN  --body "$(terraform output -raw tf_plan_role_arn)"
gh variable set AWS_APPLY_ROLE_ARN --body "$(terraform output -raw tf_apply_role_arn)"
gh variable set AWS_REGION         --body "ap-southeast-1"
```

Use them in a workflow:

```yaml
permissions:
  id-token: write   # required to request the OIDC token
  contents: read

steps:
  - uses: aws-actions/configure-aws-credentials@v4
    with:
      role-to-assume: ${{ vars.AWS_PLAN_ROLE_ARN }}   # AWS_APPLY_ROLE_ARN in the apply job on main
      aws-region: ${{ vars.AWS_REGION }}
```

If a job uses a GitHub `environment:`, its token's `sub` becomes `repo:<owner>/<repo>:environment:<name>`, and the apply role's trust policy must be updated to match.

## Notes

- **The bucket holds its own state.** Do not run `terraform destroy` here; `prevent_destroy` will refuse anyway.
- **The bucket name cannot change** without recreating the bucket and migrating every state file.
- **State files can contain secrets in plain text.** Restrict read access to this bucket.
- **Recovering a bad state:** S3 console, open the bucket, turn on *Show versions*, then restore the last good version of the state file and run `terraform plan`.
