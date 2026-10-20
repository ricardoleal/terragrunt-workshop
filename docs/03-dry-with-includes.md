# 3. DRY with includes

**Time:** 20 minutes

## Goal

Move the backend, provider, version pinning, and shared inputs into a
single `root.hcl`, and have every unit inherit them.

This is the chapter that pays for Terragrunt. Everything after it is a
consequence.

## Why it matters

In chapter 0 you counted the copies: 15 duplicated lines per directory,
multiplied by every environment and service. Every one of those copies is a
future inconsistency.

After this chapter, adding a new unit means writing **eleven lines**, and
changing `assume_role` for the whole company means editing **one file**.

## Do this

### 1. Create the shared root configuration

Create `live/root.hcl`:

```hcl
locals {
  # path_relative_to_include() returns e.g. "dev/hello",
  # so the first path segment is the environment.
  env = element(split("/", path_relative_to_include()), 0)
}

generate "versions" {
  path      = "versions.tf"
  if_exists = "overwrite"

  contents = <<EOT
terraform {
  required_version = ">= 1.6"

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}
EOT
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite"

  contents = <<EOT
provider "random" {}
EOT
}

remote_state {
  backend = "local"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite"
  }

  config = {
    path = "${get_terragrunt_dir()}/terraform.tfstate"
  }
}

inputs = {
  env = local.env
}
```

### 2. Point the units at it

Replace `live/dev/hello/terragrunt.hcl` with:

```hcl
include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "${get_repo_root()}/modules/hello"
}

inputs = {
  name = "hello"
}
```

`env` is gone from `inputs` — it now comes from the root file.

### 3. Do exactly the same for prod

Replace `live/prod/hello/terragrunt.hcl` with the **identical** content:

```hcl
include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "${get_repo_root()}/modules/hello"
}

inputs = {
  name = "hello"
}
```

Do not change `env = "prod"`. There is no `env` anymore. That is the point:
the environment comes from the directory, not from a value someone can
forget to update.

### 4. See the merge before you run it

```bash
cd live/dev/hello
terragrunt render
```

`render` prints the configuration Terragrunt computed after applying
includes, functions, and `generate` blocks. It is the single most useful
debugging command in Terragrunt, and it runs without touching any
infrastructure.

Find these in the output:

- `inputs = { env = "dev", name = "hello" }` — root's `env` merged with the unit's `name`
- `remote_state.config.path` — an absolute path ending in `.../live/dev/hello/terraform.tfstate`
- the `generate` blocks — the files Terragrunt will write into the cache

### 5. Throw away the chapter 2 state

In chapter 2, state lived inside the cache because there was no backend.
You have just changed that. Rather than migrate a toy state file, start
clean:

```bash
cd ../..
rm -rf dev/hello/.terragrunt-cache prod/hello/.terragrunt-cache
```

> **In real life you would never do that.** Changing a backend means
> migrating state, usually `terraform init -migrate-state` (Terragrunt
> runs it for you when the backend block changes). We are wiping it because
> the resources are disposable `random_pet`s and re-creating one takes a
> second. Chapter 6 comes back to this.

### 6. Apply both units

```bash
cd dev/hello && terragrunt apply
cd ../../prod/hello && terragrunt apply
```

Now look next to each config:

```bash
cd ../../..
ls live/dev/hello live/prod/hello
```

```
live/dev/hello:
terragrunt.hcl  terraform.tfstate

live/prod/hello:
terragrunt.hcl  terraform.tfstate
```

State is now durable, on disk, one file per unit.

### 7. Prove there is no duplication

```bash
diff live/dev/hello/terragrunt.hcl live/prod/hello/terragrunt.hcl
```

No output. The two files are byte-for-byte identical and still deploy to
different environments with different state files.

```bash
terragrunt output --working-dir live/dev/hello
terragrunt output --working-dir live/prod/hello
```

Different names, different `env`, same source file.

## You should see

`terragrunt render` prints something close to:

```hcl
terraform {
  source = "/Users/you/terragrunt-workshop/modules/hello"
}

remote_state {
  backend = "local"
  config = {
    path = "/Users/you/terragrunt-workshop/live/dev/hello/terraform.tfstate"
  }
}

generate "versions" {
  path      = "versions.tf"
  if_exists = "overwrite"
  contents  = "terraform {\n  required_version = \">= 1.6\"\n..."
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite"
  contents  = "provider \"random\" {}\n"
}

inputs = {
  env  = "dev"
  name = "hello"
}
```

And after applying:

```bash
$ terragrunt output --working-dir live/prod/hello
env  = "prod"
name = "hello-legal-aardvark"
```

## Understanding what just happened

**`include "root"`** — merges another Terragrunt configuration into this
unit. The name `"root"` is arbitrary; it becomes a label you can reference
with `include.root.locals` when you add `expose = true`.

**`find_in_parent_folders("root.hcl")`** — walks up from the unit directory
until it finds a file with that name. This is why units can live at any
depth without hard-coding `../../..` to find the shared config.

**`path_relative_to_include()`** — the path from the included file to the
unit, here `dev/hello`. We take its first segment to get `dev`. One
function, used for the environment name today and for the S3 state key in
chapter 6.

**`generate` blocks** — write files into the cache directory before
Terraform runs. `if_exists = "overwrite"` matters because Terragrunt may
reuse a cache directory; without it, a stale generated file would survive a
change to `root.hcl` and confuse you.

**`remote_state`** — configures Terraform's backend and can create the
bucket for you. We use `backend = "local"` so the workshop needs no cloud.
Chapter 6 shows the S3 version, which is a two-line change to this file and
nothing else.

> **A note on `required_providers`.** We generate the provider requirements
> centrally, so `modules/hello/main.tf` deliberately does not declare
> `required_providers`. If a module declares the same provider constraint
> *and* `root.hcl` generates it, Terraform fails with a duplicate
> requirement error. Pick one place. Central pinning is right for a
> repository where every unit is deployed together; per-module pinning is
> right for modules you publish to other teams.

### Optional: expose values to units

If a unit needs to read a local from `root.hcl` directly, mark the include:

```hcl
include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

inputs = {
  name      = "hello"
  team      = include.root.locals.team
}
```

That is how you share a value that is not a Terraform input, such as a
bucket name used only in a `dependency` block.

## If it breaks

| Symptom | Fix |
|---|---|
| `Error: find_in_parent_folders: Could not find a file named root.hcl` | `root.hcl` is not at `live/root.hcl`, or you are running outside `live/`. |
| `Error: Backend configuration changed` | You skipped step 5. Delete the unit's `.terragrunt-cache` and re-run. |
| `Duplicate required providers configuration` | You added `required_providers` to a module while `root.hcl` also generates it. Remove one. |
| `env` is `""` or missing | The unit is not two levels under `live/`. Check that the path reads `live/<env>/<unit>/terragrunt.hcl`. |
| Edits to `root.hcl` have no effect | Stale cache. `terragrunt render` will show the truth; if it is stale, remove `.terragrunt-cache`. |

Next: [Dependencies](04-dependencies.md).
