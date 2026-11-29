# Terragrunt workshop cheat sheet

The guided examples live in the [Cloud Shell tutorial](../cloudshell-tutorial.md).

## Commands used in the workshop

Change into a unit before inspecting or applying it:

```bash
cd "$(git rev-parse --show-toplevel)/dev/hello" && terragrunt render
```

```bash
terragrunt apply
```

Review the plan and confirm the apply when prompted. Inspect its output:

```bash
terragrunt output name
```

Plan selected units in dependency order from the stack directory:

```bash
cd "$(git rev-parse --show-toplevel)/dev" && terragrunt run --all --filter './hello' --filter './tour' --filter './vpc' --filter './subnet' -- plan
```

```bash
terragrunt dag graph
```

Format and validate workshop configs from the repository root:

```bash
cd "$(git rev-parse --show-toplevel)" && make fmt
```

```bash
make validate
```

## Configuration patterns

```hcl
# Find shared config above this unit, without counting ../ segments
include "root" {
  path = find_in_parent_folders("root.hcl")
}

# Read environment-specific values
locals {
  env_cfg = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

# Choose state path based on this unit's location
remote_state {
  backend = "local"
  config = {
    path = "${get_parent_terragrunt_dir()}/.state/${path_relative_to_include()}.tfstate"
  }
}

# Read another unit's output; mocks allow plan before upstream apply
dependency "vpc" {
  config_path = "../vpc"
  mock_outputs = {
    id = "vpc-mock"
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan"]
}

inputs = {
  vpc_id = dependency.vpc.outputs.id
}
```

Use the full walkthrough for output expectations, experiments and cleanup.
Mocks only stand in for unavailable outputs during the allowed commands; apply
uses the real dependency output.
