# Deployment Runbook — Step-by-Step Guide

This walks you through deploying the full stack end-to-end, phase by
phase, explaining *why* each step exists — not just the commands. Do
these in order; each phase depends on the one before it.

**Project naming convention:** everything in this deployment is prefixed
`paynaira` (S3 state bucket, ECR repo, ECS
cluster/service, IAM roles, CloudWatch resources, etc.) so it's easy to
identify in the AWS console and distinguish from anything else in the
account.

**Region:** `eu-west-1` (Ireland) throughout.

**Architecture recap:**
`Developer → GitHub → GitHub Actions (CI/CD) → ECR (images) → ECS Fargate (compute) ← ALB (traffic) → RDS PostgreSQL (data)`, with Secrets Manager feeding credentials into ECS and CloudWatch watching everything. Terraform provisions all of it as code.

---

## Phase 0 — Prerequisites

- AWS account access via AWS SSO (see the SSO setup note below if you haven't configured this yet)
- AWS CLI v2 installed
- Terraform >= 1.6 installed
- Docker installed locally (for a manual first-time image push)
- A GitHub repository you own/admin

### Authenticating with AWS SSO

If your account access is through AWS IAM Identity Center (SSO) rather than long-lived access keys:

```bash
aws configure sso
```

Follow the prompts (SSO start URL, region `eu-west-1`, pick account/role), and give the profile a name, e.g. `paynaira-deploy`. Then, in every terminal session you use for this project:

```bash
export AWS_PROFILE=paynaira-deploy
aws sts get-caller-identity   # confirms you're authenticated before doing anything else
```

When the token expires, re-authenticate with:
```bash
aws sso login --profile paynaira-deploy
```

Terraform automatically respects `AWS_PROFILE`, so no changes are needed in the `.tf` files for this.

### Why an S3 backend for Terraform state, and why set it up first

Terraform state is the "source of truth" of what's deployed. If it lives only on your laptop, your CI pipeline (GitHub Actions) can't see it, and you risk losing it. So step one is creating a remote backend — named after the project so it's unambiguous in the console.

**On locking:** older Terraform setups needed a separate DynamoDB table to prevent two `apply` runs from corrupting state simultaneously. Newer Terraform versions (this project uses `use_lockfile = true` in `main.tf`) handle locking natively inside the S3 bucket itself — so there's no DynamoDB table to create or maintain.

```bash
# Bucket for state (name must be globally unique across ALL of AWS —
# if "paynaira-tfstate" is taken, append a suffix, e.g. paynaira-tfstate-01)
aws s3api create-bucket \
  --bucket paynaira-tfstate \
  --region eu-west-1 \
  --create-bucket-configuration LocationConstraint=eu-west-1

aws s3api put-bucket-versioning \
  --bucket paynaira-tfstate \
  --versioning-configuration Status=Enabled
```

If you had to change the bucket name (because `paynaira-tfstate` was taken), update it in `terraform/main.tf`'s `backend "s3"` block before the next step.

---

## Phase 1 — Provision infrastructure with Terraform

```bash
cd terraform
terraform init      # downloads AWS provider, connects to your S3 backend
terraform plan       # ALWAYS review this before apply — shows exactly what will be created/changed/destroyed
terraform apply
```

**What to look for in the plan output** (this is the learning part): count
the resources — you should see ~40+ resources: 1 VPC, 4 subnets, 1 NAT
gateway, route tables, 3 security groups, 1 ECR repo (`paynaira-app`), 1
RDS instance (`paynaira-dev-db`), 1 ALB + target group + listener, IAM
roles/policies, ECS cluster (`paynaira-cluster`) / task def / service
(`paynaira-service`), CloudWatch alarms/dashboard/log group. The ECS task
definition uses a placeholder public image (`public.ecr.aws/nginx/nginx`)
by default so it can register successfully on this first apply — the ECS
*service* will still cycle unhealthy tasks until Phase 2 pushes your real
app image, since nginx doesn't serve the `/health` path the ALB expects.
That's expected at this stage.

Confirm the email subscription AWS sends you (from `cloudwatch.tf`'s SNS topic, `paynaira-alerts`) or you won't receive alarm notifications.

Save the outputs — you'll need several of them:
```bash
terraform output
```

---

## Phase 2 — First manual image push (before CI/CD exists yet)

This proves the container itself works before you wire up automation.

```bash
cd ../app

aws ecr get-login-password --region eu-west-1 | \
  docker login --username AWS --password-stdin <account-id>.dkr.ecr.eu-west-1.amazonaws.com

docker build -t paynaira-app .
docker tag paynaira-app:latest <ECR_REPOSITORY_URL_FROM_TF_OUTPUT>:manual-v1
docker push <ECR_REPOSITORY_URL_FROM_TF_OUTPUT>:manual-v1
```

Now point Terraform at that real image and re-apply:
```bash
cd ../terraform
terraform apply -var="container_image=<ECR_REPOSITORY_URL>:manual-v1"
```

Wait a couple of minutes, then check the ALB:
```bash
curl http://$(terraform output -raw alb_dns_name)/health
```
You should get `{"status": "ok", ...}`. If not, see **Troubleshooting** below — this is the most common sticking point (usually a security group or IAM permission issue), and working through it is genuinely the most educational part of this whole exercise.

---

## Phase 3 — Wire up GitHub Actions (the CI/CD part)

1. Push this repo to GitHub.
2. In your repo: **Settings → Secrets and variables → Actions → New repository secret**:
   - `AWS_GITHUB_ACTIONS_ROLE_ARN` = the `github_actions_role_arn` Terraform output (this role is named `paynaira-github-actions-role`)
3. `.github/workflows/deploy.yml` already uses the `paynaira-*` resource names to match the Terraform defaults — no changes needed there unless you changed `project_name`.
4. Edit `terraform/iam.tf`'s `github_oidc_assume` data source — replace `YOUR_GITHUB_ORG/YOUR_REPO` with your actual repo path, then `terraform apply` again so AWS trusts *your* repo specifically (this is the security-critical step — without it, anyone's GitHub Actions could theoretically assume your deploy role).
5. Commit and push to `main`.

**What happens now, and why it matters:** GitHub Actions requests a short-lived OIDC token, AWS's IAM trusts that token (because of step 4), assumes the deploy role, builds your image, pushes to ECR, and tells ECS to roll out a new task definition. No AWS access keys ever sit in GitHub secrets — this is the modern, more secure alternative to the old `AWS_ACCESS_KEY_ID`/`AWS_SECRET_ACCESS_KEY` pattern, and it's exactly the kind of practice AWS DevOps competency reviewers look for.

Watch it run under your repo's **Actions** tab. Then re-check:
```bash
curl http://<alb-dns-name>/health
curl http://<alb-dns-name>/db-health
```

---

## Phase 4 — Verify the full picture

- **CloudWatch dashboard**: open the `cloudwatch_dashboard_url` Terraform output (`paynaira-dashboard`) — you should see request count, 5xx errors, ECS CPU/memory.
- **CloudWatch Logs**: `/ecs/paynaira` log group should show your Flask/gunicorn output.
- **Trigger an alarm on purpose** (good learning exercise): temporarily set `ecs_desired_count = 0` and apply, watch the `paynaira-unhealthy-targets` alarm fire and email you, then set it back.
- **Test a real deploy**: change something small in `app.py` (e.g. a response message), push to `main`, and watch GitHub Actions roll out the new version with zero request failures (because of the ALB health-check-gated rolling deployment).

---

## Troubleshooting — common issues (and what they teach you)

| Symptom | Likely cause | What it teaches |
|---|---|---|
| `aws sts get-caller-identity` fails or hangs | SSO session expired | Re-run `aws sso login --profile paynaira-deploy` |
| ALB health check fails, tasks keep cycling | App not listening on `container_port`, or `/health` path wrong | ALB target group settings must exactly match your app |
| ECS task stuck "PROVISIONING" or fails to pull image | Security group blocks outbound, or subnet has no NAT route | Fargate tasks in private subnets need NAT to reach ECR |
| Task starts then dies immediately, logs show DB connection error | Security group between ECS and RDS not allowing 5432 | Reinforces the "chain of trust" SG pattern |
| `ecs:RegisterTaskDefinition` access denied in GitHub Actions | OIDC trust policy repo path doesn't match, or IAM policy missing an action | OIDC `sub` claim matching is exact-string sensitive |
| Terraform apply fails second time claiming resource exists | Manual AWS console changes drifted from state | Reinforces "everything must go through Terraform" discipline |
| S3 bucket creation fails with "BucketAlreadyExists" | `paynaira-tfstate` is globally taken by another AWS account | S3 bucket names are globally unique across all of AWS — add a suffix |

---

## Adding HTTPS (recommended before calling this "production-ready")

1. Register/verify a domain in Route 53 (or use an existing one).
2. Request a certificate in ACM (`eu-west-1`) for that domain.
3. Add an `aws_lb_listener` resource on port 443 referencing the ACM cert ARN, and change the port-80 listener to a redirect action instead of forwarding. This is a good "extend the Terraform yourself" exercise once the base pipeline works.

## Cleaning up (avoid ongoing cost)

```bash
cd terraform
terraform destroy
```
Review the plan carefully — this deletes the RDS instance too (final snapshot is skipped in non-prod per `rds.tf`).
