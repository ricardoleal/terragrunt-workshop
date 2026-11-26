include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  env_cfg = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

# The dependency block reads outputs from another stack and makes
# Terragrunt run the vpc first. Without mocks, plan would fail:
# nothing has been applied yet, so there are no outputs to read.
dependency "vpc" {
  config_path = "../vpc"

  mock_outputs = {
    id = "vpc-mock"
  }

  mock_outputs_allowed_terraform_commands = ["validate", "plan"]
}

terraform {
  source = "${get_repo_root()}/modules/subnet"
}

inputs = {
  name   = "subnet-${local.env_cfg.env}"
  vpc_id = dependency.vpc.outputs.id
  cidr   = local.env_cfg.subnet_cidr
}
