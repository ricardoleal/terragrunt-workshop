# 2. Your first unit

**Time:** 17 minutes

## Goal

Replace one of the copied Terraform directories with a Terragrunt **unit**:
a `terragrunt.hcl` file that points at a module and supplies its inputs.

## Why it matters

Until you have run one unit, Terragrunt is just a diagram. This chapter is
about the mental model: Terragrunt is a *wrapper*. It works out where the
Terraform code is, copies it somewhere it can run, generates a bit of
configuration, and then calls Terraform exactly as you would.

## Do this

### 1. Create your first unit

Create `live/dev/hello/terragrunt.hcl` with exactly this content:

```hcl
terraform {
  source = "${get_repo_root()}/modules/hello"
}

inputs = {
  name = "hello"
  env  = "dev"
}
```

That is the whole unit. Eight lines, where `baseline/dev/main.tf` had
thirty.

### 2. Run it

```bash
cd live/dev/hello
terragrunt init
terragrunt plan
```

Read the plan before applying. Terragrunt is not doing anything magic yet:
this is the same Terraform plan you saw in chapter 0.

```bash
terragrunt apply
```

Type `yes` when prompted. It is worth doing once so you see that Terragrunt
does not hide Terraform's confirmation.

### 3. Read the output

```bash
terragrunt output
terragrunt output -raw name
```

### 4. Look at what Terragrunt did

```bash
ls -a
```

```
.  ..  .terragrunt-cache  terragrunt.hcl
```

```bash
find .terragrunt-cache -maxdepth 3 -name '*.tf' -o -maxdepth 3 -name '*.tfstate'
```

Two things are worth noticing:

- The module was **copied** into the cache. Your `modules/hello/main.tf` is
  the source of truth; the cache is disposable.
- There is **no state file** next to `terragrunt.hcl`. Because this unit has
  no backend configuration yet, Terraform writes state inside the cache
  directory. That is fine for a lab and unacceptable for real work. We fix
  it in chapter 3.

### 5. Add production

Create `live/prod/hello/terragrunt.hcl`. Change one word:

```hcl
terraform {
  source = "${get_repo_root()}/modules/hello"
}

inputs = {
  name = "hello"
  env  = "prod"
}
```

```bash
cd ../../prod/hello
terragrunt init
terragrunt apply
terragrunt output -raw name
```

### 6. Compare with the baseline

Back at the repository root:

```bash
cd ../..
wc -l baseline/dev/main.tf baseline/prod/main.tf
wc -l live/dev/hello/terragrunt.hcl live/prod/hello/terragrunt.hcl
```

You have replaced 59 lines of duplicated Terraform with 16 lines of
Terragrunt configuration — and, importantly, the provider and version
constraints are now *someone else's problem* (chapter 3 makes that literal).

### 7. Clean up the baseline

The baseline has done its job:

```bash
cd baseline/dev && terraform destroy -auto-approve && cd ../..
cd baseline/prod && terraform destroy -auto-approve && cd ../..
```

Leave the `live/` units deployed. Chapter 4 needs them.

## You should see

```bash
$ terragrunt plan
...
Terraform will perform the following actions:

  # random_pet.this will be created
  + resource "random_pet" "this" {
      + id        = (known after apply)
      + length    = 2
      + prefix    = "hello"
      + separator = "-"
    }

Plan: 1 to add, 0 to change, 0 to destroy.
```

```bash
$ terragrunt output
name = "hello-quiet-moose"
env  = "dev"
```

The name is random. Yours will be different. What matters is that `dev` and
`prod` produce different names, because they each have their own state.

## Understanding the file you just wrote

**`terraform { source }`** — where the Terraform code lives. A local path
here, but it can also be a Git URL with a version tag
(`git::git@github.com:acme/modules.git//hello?ref=v1.4.2`), which is how
most teams consume shared modules.

**`inputs`** — variables for the module. Terragrunt passes them to
Terraform as variables. `random_pet` has no `name` or `env`; our module
declares those variables and forwards them.

**`get_repo_root()`** — resolves to the top of your git checkout. We use it
so the path works no matter which directory you run from, and no matter how
deeply a unit is nested. The relative equivalent here would be
`"../../../modules/hello"` (from `live/dev/hello`: up to `dev`, up to
`live`, up to the repository root). Both are valid; the relative form is
more common in production repositories, and it is also easier to get wrong.

**Everything else is Terraform.** `init`, `plan`, `apply`, `output`,
`destroy`, `state`, `console`, `import` — Terragrunt passes them through.
If you know Terraform, you already know 90% of the commands.

## If it breaks

| Symptom                                           | Fix                                                                                                                    |
| ------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| `Error: Module not found ... modules/hello`       | You are not in a git checkout, or you edited the `source` path. Run `git status`; `get_repo_root()` fails outside git. |
| `Error: Unsupported argument "name"`              | You are running the module directly with `terraform` instead of `terragrunt`.                                          |
| `Failed to query available provider packages`     | The provider download needs network access once. Retry.                                                                |
| `terragrunt: unknown command "run"`               | You have Terragrunt v0.x. Install >= 1.0.                                                                              |
| Plan shows resources to create that already exist | You are in a different unit than you think. Check `pwd` and `terragrunt output`.                                       |

Next: [DRY with includes](03-dry-with-includes.md).
