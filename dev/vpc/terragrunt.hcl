include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  env_cfg = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

# get_repo_root() is the top folder of the git repository, so this
# source line is identical from any unit, at any nesting depth.
terraform {
  source = "${get_repo_root()}/modules/vpc"
}

inputs = {
  name = "vpc-${local.env_cfg.env}"
  env  = local.env_cfg.env
  cidr = local.env_cfg.vpc_cidr
}
