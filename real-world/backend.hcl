locals {
  region = read_terragrunt_config(find_in_parent_folders("region.hcl")).locals.name
}

remote_state {
  backend = "local"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite"
  }

  config = {
    path = "${get_repo_root()}/.state/real-world/${path_relative_to_include("backend")}.tfstate"
  }
}

terraform {
  extra_arguments "floci_only" {
    commands = get_terraform_commands_that_need_vars()
    env_vars = {
      AWS_ENDPOINT_URL                    = "http://127.0.0.1:4566"
      AWS_EC2_METADATA_DISABLED           = "true"
      AWS_IGNORE_CONFIGURED_ENDPOINT_URLS = "false"
    }
  }
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite"
  contents  = <<-EOT
    provider "aws" {
      region                      = "${local.region}"
      access_key                  = "test"
      secret_key                  = "test"
      skip_credentials_validation = true
      skip_metadata_api_check     = true
      skip_requesting_account_id  = true
      skip_region_validation      = true
      s3_use_path_style           = true
      http_proxy                  = "http://127.0.0.1:1"
      https_proxy                 = "http://127.0.0.1:1"
      no_proxy                    = "127.0.0.1,localhost"

      endpoints {
        ec2                    = "http://127.0.0.1:4566"
        eks                    = "http://127.0.0.1:4566"
        rds                    = "http://127.0.0.1:4566"
        s3                     = "http://127.0.0.1:4566"
        route53                = "http://127.0.0.1:4566"
        iam                    = "http://127.0.0.1:4566"
        sts                    = "http://127.0.0.1:4566"
      }

    }
  EOT
}

generate "provider_version" {
  path      = "workshop_override.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOT
    terraform {
      required_providers {
        aws = {
          source  = "hashicorp/aws"
          version = "= 6.59.0"
        }
      }
    }
  EOT
}
