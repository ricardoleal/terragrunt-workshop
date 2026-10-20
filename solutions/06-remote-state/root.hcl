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

# Configure state in one place. Every unit gets its own object in the bucket;
# the key is the unit's path relative to this file.
#
# This is the end-of-chapter-6 version: it points at the local emulator
# started by `make emulator`, so no AWS account is needed. For real AWS,
# delete access_key, secret_key, endpoints, the four skip_* settings and
# use_path_style, and let the normal credential chain run.
remote_state {
  backend = "s3"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite"
  }

  config = {
    bucket     = "tg-state"
    key        = "${path_relative_to_include()}/terraform.tfstate"
    region     = "us-east-1"
    access_key = "test"
    secret_key = "test"
    endpoints  = { s3 = "http://127.0.0.1:4566" }

    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true

    use_path_style = true
    use_lockfile   = true
  }
}

# Inputs every unit receives. A unit can override any of these.
inputs = {
  env = local.env
}
