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
  expose         = true
}

include "region" {
  path           = find_in_parent_folders("region.hcl")
  merge_strategy = "deep"
  expose         = true
}

terraform {
  source = "tfr:///terraform-aws-modules/vpc/aws?version=6.9.0"
}

inputs = {
  name                          = "${include.region.locals.prefix}-vpc"
  cidr                          = include.environment.locals.vpc_cidr
  azs                           = ["${include.region.locals.name}a", "${include.region.locals.name}b"]
  public_subnets                = [for i in range(2) : cidrsubnet(include.environment.locals.vpc_cidr, 8, i)]
  create_igw                    = false
  enable_nat_gateway            = false
  manage_default_network_acl    = false
  manage_default_route_table    = false
  manage_default_security_group = false
}

# PoC: workaround so Digger sees files only reached through read_terragrunt_config()
locals {
  extra_digger_dependencies = [find_in_parent_folders("project.hcl")]
}
