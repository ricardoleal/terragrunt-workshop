# Shared configuration for every workshop unit.
#
# A unit opts in with:
#   include "root" {
#     path = find_in_parent_folders("root.hcl")
#   }
#
# This file itself demonstrates two path functions:
#   - path_relative_to_include()  -> "dev/tour", "prod/vpc", ...
#   - get_parent_terragrunt_dir() -> the folder that holds this file

locals {
  # The first segment of "dev/tour" is the environment.
  env = element(split("/", path_relative_to_include()), 0)
}

# Pin the Terraform version and provider versions in one place.
generate "versions" {
  path      = "versions.tf"
  if_exists = "overwrite"

  contents = <<EOT
terraform {
  required_version = ">= 1.6"

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}
EOT
}

# Configure providers in one place. No AWS account needed: the tour
# only uses the local state backend and the random provider.
generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite"

  contents = <<EOT
provider "random" {}
EOT
}

# Every stack gets its own state file, named from its folder path:
#   dev/tour  -> .state/dev/tour.tfstate
#   prod/vpc  -> .state/prod/vpc.tfstate
# This is the classic `find_in_parent_folders` + `path_relative_to_include()`
# pattern from the functions guide (sections 1 and 2).
remote_state {
  backend = "local"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite"
  }

  config = {
    path = "${get_parent_terragrunt_dir()}/.state/${path_relative_to_include()}.tfstate"
  }
}

# Inputs every unit receives. A unit can override any of these.
inputs = {
  env = local.env
}
