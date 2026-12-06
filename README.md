# ClickOps to Terraform Import with OPA Guardrails

This Cloud/DevOps governance lab brings a manually created Amazon S3 bucket and EC2 security group under Terraform management, remediates world-open SSH, and checks the proposed changes with Open Policy Agent (OPA) and Conftest before applying them.

The lab demonstrates the workflow for a **zero-downtime migration** by adopting resources in place and reviewing the plan for replacements or deletions. The captured plan showed **2 to import, 2 to add, 2 to change, and 0 to destroy**. The before and after console views show the same security group ID with a narrower SSH rule. The lab uses an unattached security group, so the evidence establishes resource continuity without measuring application uptime.

- **Infrastructure ownership** — Version-controlled Terraform configuration records the desired state, and `ManagedBy = Terraform` makes ownership visible in AWS.
- **Security drift remediation** — The plan restricts SSH to one approved CIDR, configures all four S3 public access blocks, and declares SSE-S3 encryption with `AES256`.
- **Pre-apply governance** — Rego evaluates the saved plan before it reaches AWS. GitHub Actions runs the policy unit tests, Terraform formatting and validation, and ShellCheck on pushes and pull requests targeting `main`.

**Cost target** — This $0 AWS Free Tier lab uses an empty S3 bucket and an unattached security group in an existing VPC. Keep the bucket empty, avoid provisioning compute, and clean up after verification. S3 pricing depends on usage and account eligibility. [Amazon S3 pricing](https://aws.amazon.com/s3/pricing/)

## Architecture

```mermaid
flowchart LR
    A["AWS Console<br/>ClickOps S3 bucket and insecure security group"]
    B["Terraform import {} and plan<br/>Save tfplan.binary"]
    C["OPA / Conftest Policy Gate<br/>Block SSH from 0.0.0.0/0<br/>Require ownership tag and S3 public access blocks"]
    D["Terraform Apply<br/>Remediated AWS state"]
    A --> B
    B -->|Plan JSON| C
    C -->|Pass| D
```

| Terraform address | Role in the migration |
| --- | --- |
| `aws_s3_bucket.legacy_app` | Imports the existing bucket by name and applies `ManagedBy = Terraform`, `Environment = dev`, and `Migration = clickops-import`. |
| `aws_s3_bucket_public_access_block.legacy_app` | Configures all four bucket-level public access block flags. |
| `aws_s3_bucket_server_side_encryption_configuration.legacy_app` | Configures default server-side encryption using `AES256`. |
| `aws_security_group.legacy_web` | Imports the existing group by ID, limits TCP 22 to `allowed_ssh_cidr`, permits all outbound IPv4 traffic, and applies `ManagedBy = Terraform` and `Environment = dev`. |
| `data.aws_security_group.legacy_web` | Reads the existing group's VPC ID so the managed configuration matches its placement. |

The two import declarations live in [`terraform/imports.tf`](terraform/imports.tf). The managed resources and VPC lookup are defined in [`terraform/main.tf`](terraform/main.tf).

## Policy-as-Code guardrails

The Rego policy uses package `main` for Conftest and OPA. It evaluates the planned `change.after` values in Terraform's `resource_changes` and skips data sources and deletion-only entries. [`policy/terraform.rego`](policy/terraform.rego)

| Rule | What the policy denies |
| --- | --- |
| Block public IPv4 SSH | An inline `aws_security_group` ingress rule from `0.0.0.0/0` that allows TCP port 22, a TCP range that includes 22, or all protocols. |
| Require Terraform ownership | A planned `aws_s3_bucket` or `aws_security_group` with a missing or incorrect `ManagedBy = Terraform` tag. |
| Require S3 public access blocks | A planned `aws_s3_bucket_public_access_block` with any missing or non-true flag among `block_public_acls`, `block_public_policy`, `ignore_public_acls`, and `restrict_public_buckets`. |

The rules cover inline IPv4 security group ingress and public access block resources present in the plan. Terraform declares encryption separately in the bucket configuration.

The five unit tests cover world-open SSH across single ports, port ranges, and all-protocol rules, missing or incorrect ownership tags, every missing or false S3 flag, a compliant plan, and the exclusion of data sources and deletion-only changes. Run them from the repository root with OPA 1.x. [`policy/terraform_test.rego`](policy/terraform_test.rego)

```bash
opa test policy/ -v
```

The [CI workflow](.github/workflows/ci.yml) runs these tests against plan fixtures. The live AWS plan is checked locally by the helper script in the Quick Start.

## Quick Start

### 1. Set up your tools and AWS session

Use Bash, the AWS CLI with sandbox account credentials, Terraform **1.6 or later**, and a Rego v1-capable Conftest release. The verification helper can also use OPA 1.x or Docker. Terraform introduced declarative `import {}` blocks in 1.5 and added variable-based import IDs in 1.6, which this repository uses. [HashiCorp's Terraform 1.6 release overview](https://www.hashicorp.com/pt/blog/terraform-1-6-adds-a-test-framework-for-enhanced-code-validation)

```bash
git clone https://github.com/paing-c/clickops-to-terraform-import-opa.git
cd clickops-to-terraform-import-opa
export AWS_REGION=ap-southeast-1
./scripts/check_aws_identity.sh
```

Confirm that the printed AWS account and region match the console session. Use the same region for both resources and `aws_region` below.

### 2. Create the legacy resources in the AWS Console

1. In **S3 → Buckets**, create a general-purpose bucket with a globally unique name. Keep it empty and keep the console's Block Public Access settings enabled. Record the bucket name.
2. In **EC2 → Security Groups**, create a group in an existing VPC with the name `clickops-legacy-web-sg` and the description `Legacy web security group imported from ClickOps`. Match both strings exactly to avoid a replacement proposal.
3. Add an inbound **SSH / TCP 22** rule from `0.0.0.0/0` and keep the default all-traffic IPv4 outbound rule. Leave the group unattached so the intentionally insecure rule exposes no workload. Record the security group ID.

### 3. Configure the import and save the plan

Create `terraform/terraform.tfvars` using the values from your account.

```hcl
aws_region          = "ap-southeast-1"
clickops_bucket_name = "replace-with-your-unique-bucket-name"
clickops_sg_id       = "sg-replace-with-your-id"
allowed_ssh_cidr    = "203.0.113.10/32"
```

`203.0.113.10/32` is the lab's documentation-only default. For an authorized live SSH use case, set the approved administrator's public IPv4 address as a `/32`. Git ignores the local variable file, Terraform state, and saved plans.

From the repository root, initialize Terraform and save the plan in `terraform/`.

```bash
cd terraform
terraform init
terraform plan -out=tfplan.binary
cd ..
```

Review the output for both imports, the scoped SSH rule, the ownership tags, and the S3 controls. Proceed only if the plan shows zero resources to destroy and no replacement of the bucket or security group.

### 4. Evaluate and apply the same plan

From the repository root, run the policy gate and apply the saved plan only if it passes.

```bash
./scripts/verify_opa.sh && terraform -chdir=terraform apply tfplan.binary
```

The helper renders `terraform/tfplan.binary` to `terraform/tfplan.json` and evaluates it using local Conftest, local OPA, or the Docker Conftest image, in that order. If a guardrail denies the plan, update the configuration or inputs, generate a fresh saved plan, and rerun the gate.

Use the Terraform outputs to confirm the bucket ARN, bucket ID, and security group ID.

```bash
terraform -chdir=terraform output
```

In AWS, verify the imported security group ID, its restricted SSH source, and the two ownership/environment tags. On the bucket, verify Block Public Access under **Permissions** and SSE-S3 under **Properties**.

### 5. Destroy the lab resources

After a successful apply, destroy only the dedicated lab resources. This deletes the imported bucket and security group. Confirm the bucket is empty and the group remains unattached, then review the destroy plan at the confirmation prompt.

```bash
cd terraform
terraform destroy
cd ..
```

If you stop before applying the import plan, delete the resources you created manually in the AWS Console. Terraform only manages them after the import is applied.

## Verification Screenshots

### 1. S3 bucket created in the AWS Console

The ClickOps bucket starts empty and is ready to import.

![AWS S3 console showing successful bucket creation and zero objects](docs/screenshots/01-aws-console-clickops-s3.png)

### 2. Security group before remediation

The legacy inbound rule allows SSH on TCP 22 from any IPv4 address.

![EC2 security group inbound rules showing SSH on TCP 22 from 0.0.0.0/0](docs/screenshots/02-aws-console-clickops-sg-insecure.png)

### 3. Terraform import plan and policy pass

The saved plan shows two imports, two additions, two changes, and zero destroys. Conftest reports zero failures.

![Terminal showing the Terraform import plan with zero destroys and a passing Conftest evaluation](docs/screenshots/03-terraform-import-plan-and-opa-pass.png)

### 4. Security group after remediation

The same security group now restricts SSH to the lab's `203.0.113.10/32` CIDR.

![EC2 console showing the imported security group with SSH restricted to 203.0.113.10/32](docs/screenshots/04-aws-console-sg-remediated.png)

### 5. Terraform ownership tags in AWS

The imported security group shows `ManagedBy = Terraform` and `Environment = dev`.

![EC2 console Tags tab showing ManagedBy Terraform and Environment dev](docs/screenshots/05-aws-console-sg-tags-terraform.png?v=2?v=2)
