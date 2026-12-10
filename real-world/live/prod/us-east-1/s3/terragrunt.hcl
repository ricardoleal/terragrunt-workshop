include "backend" {
  path = find_in_parent_folders("backend.hcl")
}

include "tags" {
  path           = find_in_parent_folders("tags.hcl")
  merge_strategy = "deep"
}

include "environment" {
  path           = find_in_parent_folders("environment.hcl")
  merge_strategy = "deep"
}

include "region" {
  path           = find_in_parent_folders("region.hcl")
  merge_strategy = "deep"
  expose         = true
}

terraform {
  source = "tfr:///terraform-aws-modules/s3-bucket/aws?version=5.18.0"
}

inputs = {
  bucket = "${include.region.locals.prefix}-assets"
}

# PoC: workaround so Digger sees files only reached through read_terragrunt_config()
locals {
  extra_digger_dependencies = [find_in_parent_folders("project.hcl")]
}
