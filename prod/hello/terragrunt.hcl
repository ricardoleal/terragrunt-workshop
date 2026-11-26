# Same file as dev/hello/terragrunt.hcl. Only the path to env.hcl
# differs — and even that is found, not typed.

include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  env_cfg = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${get_repo_root()}/modules/hello"
}

inputs = {
  name = "hello"
  env  = local.env_cfg.env
}
