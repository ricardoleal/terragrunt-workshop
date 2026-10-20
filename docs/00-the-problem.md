# 0. The problem: copy, paste, drift

**Time:** 10 minutes

## Goal

See the exact pain Terragrunt removes, using plain Terraform, before we
introduce any new tool.

## Why it matters

Terraform is excellent at describing resources. It has no opinion about
the code *around* those resources: how many times you repeat a backend
block, or whether `dev` and `prod` are allowed to drift apart.

Most teams start the way `baseline/` does — copy the directory, change a
few values — and pay for it later.

## Do this

### 1. Look at the "before" repository

Two directories, one per environment:

```bash
ls -R baseline
```

Open both files side by side:

```bash
diff -u baseline/dev/main.tf baseline/prod/main.tf
```

### 2. Deploy both with plain Terraform

```bash
cd baseline/dev
terraform init
terraform apply -auto-approve
terraform output name
```

Then the same for prod:

```bash
cd ../prod
terraform init
terraform apply -auto-approve
terraform output name
```

Finally, come back to the repository root:

```bash
cd ../..
```

### 3. Count what you just duplicated

Look at the diff again. The differences are only:

- the provider version constraint (`~> 3.6` vs `~> 3.5`)
- the `length` of the generated name (`2` vs `3`)

Everything else is identical, including the `terraform` block, the
`required_providers` block, the `backend` block, and the `provider` block.
That is roughly 15 lines copied per directory.

Now scale it: 20 services across 3 environments is **60 root modules and 60
copies of the backend block**. Adding `assume_role` to every one of them is
a 60-file pull request, and the drift you just saw happens by default.

## You should see

Your `diff` output should look like this:

```
--- baseline/dev/main.tf
+++ baseline/prod/main.tf
@@
-      version = "~> 3.6"
+      version = "~> 3.5"
@@
-  length = 2
+  length = 3
```

And one state file per directory:

```bash
find baseline -name '*.tfstate'
```

```
baseline/dev/terraform.tfstate
baseline/prod/terraform.tfstate
```

## What Terragrunt adds

Terragrunt is a thin wrapper around Terraform. It does not replace
Terraform; it removes the code you should never have had to write:

| Problem in `baseline/`                         | Terragrunt feature                   |
| ---------------------------------------------- | ------------------------------------ |
| Backend block copied everywhere                | `remote_state` in one `root.hcl`     |
| Provider and version blocks copied everywhere  | `generate` blocks                    |
| Shared inputs copied everywhere                | `inputs` inherited through `include` |
| Passing one module's output to another by hand | `dependency` blocks                  |
| Running `terraform apply` 60 times             | `terragrunt run --all`               |
| No ordering between modules                    | dependency graph, executed in order  |

Every Terragrunt feature has to be *earned* by a problem you feel first.
That is why we start here.

> **Why `random_pet` instead of AWS?** A workshop should not require an
> AWS account, credentials, or money to teach Terragrunt. `random_pet`
> creates a real resource with a real state file, so `dependency`,
> `run --all`, and backends all behave exactly as they do with EC2 or S3.
> Only the resource type differs.

## If it breaks

| Symptom                                     | Fix                                                                                             |
| ------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| `terraform: command not found`              | Run `make bootstrap`, or install Terraform with `brew install terraform`.                       |
| `Error: Unsupported Terraform Core version` | You have Terraform < 1.6. Upgrade it.                                                           |
| `apply` asks for confirmation               | You omitted `-auto-approve`. Either answer `yes` or add the flag.                               |
| Provider download times out                 | You are offline. The first `init` needs to reach the registry once; retry on a working network. |

## Clean up

Leave the baseline deployed for now — chapter 1 compares against it. You
will destroy it in chapter 2.

Next: [Setup](01-setup.md).
