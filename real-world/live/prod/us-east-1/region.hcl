locals {
  name        = "us-east-1"
  short_name  = "use1"
  project_cfg = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  project     = local.project_cfg.project
  dns_name    = local.project_cfg.dns_name
  environment = read_terragrunt_config(find_in_parent_folders("environment.hcl")).locals.name
  prefix      = "${local.project}-${local.environment}-${local.short_name}"
}

inputs = {
  tags = {
    Region = local.name
  }
}
