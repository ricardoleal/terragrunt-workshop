# Stop 1 and 2 — the smallest unit in the tour.
#
# Two functions do all the work:
#   find_in_parent_folders("root.hcl")  -> include the shared config
#   find_in_parent_folders("env.hcl")   -> find this environment's settings
#
# Neither line counts ../../.., so the same file works from any depth.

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
