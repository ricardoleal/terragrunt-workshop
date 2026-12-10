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
  source = "tfr:///terraform-aws-modules/eks/aws?version=21.30.2"
}

dependency "vpc" {
  config_path = "../vpc"
  mock_outputs = {
    vpc_id         = "vpc-00000001"
    public_subnets = ["subnet-00000001", "subnet-00000002"]
  }
  mock_outputs_allowed_terraform_commands = ["plan", "validate"]
}

inputs = {
  name                                     = "${include.region.locals.prefix}-eks"
  vpc_id                                   = dependency.vpc.outputs.vpc_id
  subnet_ids                               = dependency.vpc.outputs.public_subnets
  enable_irsa                              = false
  create_kms_key                           = false
  encryption_config                        = null
  create_cloudwatch_log_group              = false
  enabled_log_types                        = []
  create_security_group                    = false
  create_node_security_group               = false
  create_primary_security_group_tags       = false
  enable_cluster_creator_admin_permissions = false
}

# PoC: workaround so Digger sees files only reached through read_terragrunt_config()
locals {
  extra_digger_dependencies = [find_in_parent_folders("project.hcl")]
}
