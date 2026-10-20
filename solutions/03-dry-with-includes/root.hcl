# Shared configuration for every unit in this repository.
#
# A unit opts in with:
#   include "root" {
#     path = find_in_parent_folders("root.hcl")
#   }
#
# Everything below is merged into that unit's configuration.

locals {
  # path_relative_to_include() returns e.g. "dev/hello",
  # so the first path segment is the environment.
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

# Configure providers in one place.
# With AWS this block would carry region, assume_role, default_tags, and so on.
generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite"

  contents = <<EOT
provider "random" {}
EOT
}

# Configure state in one place. Every unit gets its own state file,
# next to its terragrunt.hcl. Swap `local` for `s3` and the rest of
# the repository does not change at all. See docs/06-backends.md.
remote_state {
  backend = "local"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite"
  }

  config = {
    path = "${get_terragrunt_dir()}/terraform.tfstate"
  }
}

# Inputs every unit receives. A unit can override any of these.
inputs = {
  env = local.env
}
