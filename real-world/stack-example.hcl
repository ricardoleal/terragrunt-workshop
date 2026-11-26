locals {
  environment = read_terragrunt_config(find_in_parent_folders("environment.hcl")).locals.name
  region      = read_terragrunt_config("${get_terragrunt_dir()}/region.hcl").locals.name
}

unit "vpc" {
  source = "${get_repo_root()}/real-world/live/${local.environment}/${local.region}/vpc"
  path   = "vpc"
}

unit "eks" {
  source = "${get_repo_root()}/real-world/live/${local.environment}/${local.region}/eks"
  path   = "eks"
}

unit "rds" {
  source = "${get_repo_root()}/real-world/live/${local.environment}/${local.region}/rds"
  path   = "rds"
}

unit "s3" {
  source = "${get_repo_root()}/real-world/live/${local.environment}/${local.region}/s3"
  path   = "s3"
}

unit "route53" {
  source = "${get_repo_root()}/real-world/live/${local.environment}/${local.region}/route53"
  path   = "route53"
}
