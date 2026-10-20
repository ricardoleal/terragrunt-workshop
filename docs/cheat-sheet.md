# Terragrunt cheat sheet

One page. Print it.

## Commands

```bash
# Everyday
terragrunt init                  # same as terraform init
terragrunt plan
terragrunt apply
terragrunt destroy
terragrunt output -raw name
terragrunt state list

# Across every unit below the current directory
terragrunt run --all --non-interactive -- plan
terragrunt run --all --non-interactive -- apply
terragrunt run --all --non-interactive -- destroy

# This unit and everything that depends on it
terragrunt run --graph --non-interactive -- plan

# Discovery
terragrunt find                  # list units
terragrunt list                  # list units and stacks
terragrunt dag graph             # dependency graph as DOT
terragrunt render                # merged config, no infrastructure touched
terragrunt info                  # resolved settings for this unit

# Hygiene
terragrunt hcl fmt               # format every .hcl file
terragrunt hcl fmt --check       # CI: fail if unformatted
terragrunt hcl validate --all    # CI: parse and validate every unit

# Chapter 6: a real S3 backend with no AWS account
make emulator                    # install + start fakecloud, create s3://tg-state
make emulator-ls                 # list the objects in the bucket
make emulator-status             # running? how many objects?
make emulator-down               # stop it (state stays on disk)
```

## Filtering

```bash
terragrunt run --all --filter 'prod/**' -- plan
terragrunt run --all --filter 'app' -- plan
terragrunt run --all --filter './dev/** | !name=app' -- plan
terragrunt run --all --filter '[main...HEAD]' -- plan
terragrunt run --all --filter-affected -- plan
terragrunt run --all --filter 'type=unit' -- plan

# Preview what a filter matches before running anything
terragrunt find --filter 'prod/**'
```

Filters accept paths, names, `type=unit|stack`, `reading=<file>` (units
that read a file — great for "who uses root.hcl?"), git ranges
`[base...HEAD]`, and graph traversal (`foo...` dependencies,
`...foo` dependents, `...foo...` both).

## The blocks

```hcl
# Where the Terraform code lives
terraform {
  source = "${get_repo_root()}/modules/hello"
}

# Variables for the module
inputs = {
  name = "hello"
}

# Inherit everything from the shared config
include "root" {
  path = find_in_parent_folders("root.hcl")
}

# Read a local from the included config
include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}
# ... then: include.root.locals.env

# Another unit's outputs
dependency "hello" {
  config_path = "../hello"

  mock_outputs = {
    name = "mock-hello"
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan"]
}

# Run something before/after Terraform
terraform {
  before_hook "fmt" {
    commands = ["plan", "apply"]
    execute  = ["terraform", "fmt"]
  }
}
```

## In `root.hcl`

```hcl
# Derive the environment from the directory: "dev/hello" -> "dev"
locals {
  env = element(split("/", path_relative_to_include()), 0)
}

# Write a file next to the module before Terraform runs
generate "versions" {
  path      = "versions.tf"
  if_exists = "overwrite"
  contents  = <<EOT
terraform {
  required_version = ">= 1.6"
  required_providers {
    random = { source = "hashicorp/random", version = "~> 3.6" }
  }
}
EOT
}

# State, one file per unit
remote_state {
  backend  = "local"
  generate = { path = "backend.tf", if_exists = "overwrite" }
  config   = { path = "${get_terragrunt_dir()}/terraform.tfstate" }
}

# Inputs every unit inherits; a unit can override any key
inputs = {
  env = local.env
}
```

## The same, on S3

```hcl
remote_state {
  backend = "s3"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite"
  }

  config = {
    bucket       = "acme-terragrunt-state"
    key          = "${path_relative_to_include()}/terraform.tfstate"
    region       = "eu-west-1"
    encrypt      = true
    use_lockfile = true          # Terraform >= 1.10, no DynamoDB needed
  }
}
```

The same block against the local emulator from chapter 6. Only the endpoint,
the dummy keys, the `skip_*` settings and `use_path_style` change:

```hcl
remote_state {
  backend = "s3"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite"
  }

  config = {
    bucket     = "tg-state"
    key        = "${path_relative_to_include()}/terraform.tfstate"
    region     = "us-east-1"
    access_key = "test"
    secret_key = "test"
    endpoints  = { s3 = "http://127.0.0.1:4566" }

    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true

    use_path_style = true
    use_lockfile   = true
  }
}
```

## Pinning the binaries

Config pins what Terraform *accepts*; version files pin the *binary* that runs.

| Where                                   | Pins                            | Read by           |
| --------------------------------------- | ------------------------------- | ----------------- |
| `root.hcl` `required_version`           | the Terraform core the config allows | Terraform itself |
| `required_providers` + lock file        | provider versions               | `init`            |
| `.terraform-version`, `.terragrunt-version` | the binaries on `PATH`      | tenv, tfenv, asdf |
| `mise.toml`                             | the binaries, via `mise install`| mise              |

```bash
cat .terraform-version .terragrunt-version   # 1.16.4 / 1.1.6
tenv tf detect                               # what runs here (installs if auto-install on)
tenv tg detect
tenv tf detect --install                     # install a missing pinned version
tenv tf detect -n                            # report only, never download
tenv tf use 1.16.4 -i                        # make it the global default
tenv tf use -w 1.16.4                        # write .terraform-version here
tenv tg use -w 1.1.6                         # write .terragrunt-version here
tenv tf list                                 # versions installed locally
tenv tf install 1.16.4                       # install an exact version
tenv tg install 1.1.6
```

`detect` prints `will be run from this directory` even when the version is not
downloaded. With `TENV_AUTO_INSTALL=false` (tenv's default) the proxy then
fails with `no compatible version found locally`; `make bootstrap` seeds the
pinned pair, and `tenv tf detect --install` adds a version you just pinned.

`make bootstrap` puts tenv and both proxies in `~/.local/bin`, next to
`fakecloud` and `s5cmd` from `make emulator`. Keep that directory ahead of the
rest of your `PATH`, or the proxies are bypassed by older system binaries.

No version file? tenv falls back to asking GitHub for **latest**: slower,
rate-limited, and nondeterministic. A repo without one is a repo where
"works on my machine" starts.

## Functions worth knowing

| Function                             | Returns                                           |
| ------------------------------------ | ------------------------------------------------- |
| `get_terragrunt_dir()`               | Absolute path of the unit                         |
| `get_repo_root()`                    | Absolute path of the git checkout                 |
| `find_in_parent_folders("root.hcl")` | Path to the nearest matching file                 |
| `path_relative_to_include()`         | Unit path relative to `root.hcl`, e.g. `prod/app` |
| `get_parent_terragrunt_dir()`        | Directory of the included config                  |
| `get_env("NAME", "default")`         | Environment variable                              |

## Mental model

```
live/prod/app/terragrunt.hcl
        │
        ├── include ──────► live/root.hcl
        │                     ├── generate  → versions.tf, provider.tf
        │                     ├── remote_state → backend.tf (own state file)
        │                     └── inputs    → env = "prod"
        │
        ├── source ───────► modules/app  (copied into .terragrunt-cache)
        │
        └── dependency ───► live/prod/hello (DAG edge)
```

- One directory = one unit = one state file.
- The directory path *is* the environment and, on S3, the state key.
- `.terragrunt-cache` is disposable. Never edit anything inside it.
- If something is surprising, `terragrunt render` tells you the truth.

## Gotchas

- `run --all` needs `--non-interactive` in scripts, or it can wait on a
  prompt about external dependencies.
- `run --all apply` adds `-auto-approve` automatically.
- `mock_outputs` must have the same keys and types as the real outputs.
- Never allow mocks for `apply` or `destroy`.
- A module and `root.hcl` must not both declare `required_providers` for
  the same provider.
- `--filter` needs quoting; your shell expands `*` before Terragrunt sees it.
- `TF_PLUGIN_CACHE_DIR` misbehaves with `run --all`. Use Terragrunt's
  provider cache server instead.
- Changing `remote_state` while old state exists gives "Backend configuration
  changed". In the lab: `make clean`, then apply against the new backend.
