# Per-environment settings. Every unit reads this file with:
#   read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
# This is the "reuse per-env settings" pattern from the functions guide.
locals {
  env         = "prod"
  vpc_cidr    = "10.1.0.0/16"
  subnet_cidr = "10.1.1.0/24"
}
