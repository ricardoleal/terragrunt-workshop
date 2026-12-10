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
  source = "tfr:///terraform-aws-modules/rds/aws?version=7.2.2"
}

dependency "vpc" {
  config_path = "../vpc"
  mock_outputs = {
    public_subnets            = ["subnet-00000001", "subnet-00000002"]
    default_security_group_id = "sg-00000000000000000"
  }
  mock_outputs_allowed_terraform_commands = ["plan", "validate"]
}

inputs = {
  identifier                  = "${include.region.locals.prefix}-db"
  engine                      = "postgres"
  instance_class              = "db.t3.micro"
  allocated_storage           = 20
  username                    = "workshop"
  password_wo                 = "workshop-only"
  password_wo_version         = 1
  manage_master_user_password = false
  create_db_subnet_group      = true
  create_db_parameter_group   = false
  create_db_option_group      = false
  subnet_ids                  = dependency.vpc.outputs.public_subnets
  vpc_security_group_ids      = [dependency.vpc.outputs.default_security_group_id]
  skip_final_snapshot         = true
}

# PoC: workaround so Digger sees files only reached through read_terragrunt_config()
locals {
  extra_digger_dependencies = [find_in_parent_folders("project.hcl")]
}
