# CI workflows

Workflow files live in [`.github/workflows`](../.github/workflows).

| Workflow | Trigger | Jobs |
|---|---|---|
| [`terraform.yml`](../.github/workflows/terraform.yml) | PRs and pushes to `main` that touch `infra/terraform/**` or the workflow itself | `plan` on PRs, `apply` on `main` |

Both jobs run in `infra/terraform/bootstrap` and sign in to AWS through GitHub OIDC. The role ARNs and region come from repository variables; see [Terraform bootstrap](terraform-bootstrap.md#github-actions-setup).

> [!IMPORTANT]
> `apply` is not gated. Every push to `main` that touches `infra/terraform/**` or the workflow runs `terraform apply -auto-approve`, so review the PR's `plan` output before merging.

## Running workflows locally with act

[act](https://github.com/nektos/act) runs GitHub Actions jobs in Docker on your machine, so a workflow change can be checked before it is pushed. Run every command below from the repo root.

| Job | Local run | Why |
|---|---|---|
| `plan` | Real run | Read-only, so it is safe to run every step against AWS |
| `apply` | Dry run only | A real run would execute `terraform apply -auto-approve` and change infrastructure |

## Setup

### 1. Install the tools

- Docker, running
- act: `winget install nektos.act` (or `choco install act-cli`, `brew install act`)
- AWS CLI, signed in to the target account: `aws sso login`

### 2. Know where the files are

```
.actrc                      default flags for every act run (must stay at the repo root)
.github/
  act/
    push-main.json          fake push-to-main event for the apply job
    .env.act                your AWS credentials (gitignored, created in step 3)
  workflows/
    terraform.yml           the workflow itself
```

act reads `.actrc` only from the folder you run it in and from your home folder, so it stays at the repo root. It holds the flags every run needs:

```
-P ubuntu-latest=catthehacker/ubuntu:act-latest
--env-file .github/act/.env.act
--var AWS_REGION=ap-southeast-1
--var AWS_PLAN_ROLE_ARN=
--var AWS_APPLY_ROLE_ARN=
```

| Line | Purpose |
|---|---|
| `-P ubuntu-latest=...` | Runs `ubuntu-latest` jobs in act's medium image, so act doesn't ask which image to use on the first run |
| `--env-file` | Loads your AWS credentials into each job |
| `--var AWS_REGION=...` | Stands in for the repository variable on GitHub |
| `--var AWS_*_ROLE_ARN=` | Left empty on purpose; see step 3 |

These flags are hidden from the commands below. If a run behaves unexpectedly, check `.actrc` first.

### 3. Export AWS credentials

act cannot issue a GitHub OIDC token, and the CI roles only trust GitHub's OIDC provider, so `role-to-assume` cannot work locally. Instead, `.actrc` passes your own credentials and leaves the role variables empty, and `configure-aws-credentials` uses the credentials from the environment.

Export your SSO session to the env file (`.env.*` is gitignored):

```powershell
aws configure export-credentials --format env-no-export | Out-File -Encoding ascii .github/act/.env.act
```

The credentials expire with your SSO session; rerun the command after `aws sso login`. Only the `plan` run needs this file.

### 4. Check that act sees the jobs

```powershell
act -l
```

## Run `plan`

```powershell
act pull_request -j plan
```

This runs every step for real: `fmt -check`, `init`, `validate` and `plan` against the real state bucket. It reads from AWS and changes nothing. The job ends with `🏁 Job succeeded` or `Job failed`, and act exits with code 1 if any step fails.

Check the `Plan:` line near the end: it shows what an apply would change.

## Run `apply` (dry run)

```powershell
act push -j apply -e .github/act/push-main.json -n
```

`-n` walks through the job without starting a container or running any step, so it doesn't use your AWS credentials and changes nothing.

The `apply` job only runs when `github.ref` is `refs/heads/main`. act takes the ref from the current branch unless the event payload sets one, so [`push-main.json`](../.github/act/push-main.json) fakes a push to `main`:

```json
{"ref":"refs/heads/main"}
```

A dry run exits with code 1 and prints the error if the workflow itself is broken, but it cannot catch errors that only appear when a step runs:

| Caught by the dry run | Not caught |
|---|---|
| Invalid YAML, such as bad indentation | A misspelled shell command, such as `terraform applyy` |
| Schema and expression errors in `if:`, `with:` and similar fields | Terraform errors (provider, state or permission problems) |
| An action reference that doesn't exist, such as `setup-terraform@v999` | AWS credential errors |
| The job not running for the event (it shows as skipped) | |

The `apply` job shares its setup steps (`checkout`, `setup-terraform`, `configure-aws-credentials`, `init`) with `plan`, so a passing `plan` run covers most of the right column. Only the `terraform apply` step itself goes untested locally.

> [!WARNING]
> Do not drop `-n` here. Without it, act runs `terraform apply -auto-approve` with your credentials and changes real infrastructure.

## Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `apply` job is skipped | `-e .github/act/push-main.json` is missing, so the ref is your current branch |
| `act` asks which image to use | `.actrc` is missing or you're not running from the repo root |
| `Could not find any stages to run` | Missing or unknown event name; use `pull_request` for `plan` and `push` for `apply` |
| `Credentials could not be loaded` | `.github/act/.env.act` is missing or empty; rerun `aws configure export-credentials` |
| `ExpiredToken` | SSO session ended; `aws sso login`, then export again |
| `Could not assume role with OIDC` | A role variable is set; check that `.actrc` still has `--var AWS_PLAN_ROLE_ARN=` |
| `terraform: Permission denied` | `setup-terraform`'s wrapper script can't run under act; keep `terraform_wrapper: false` in the workflow |
| `Error acquiring the state lock` | Another plan/apply holds the lock; wait, or `terraform force-unlock <id>` if it is stale |
