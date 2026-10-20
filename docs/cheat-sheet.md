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
