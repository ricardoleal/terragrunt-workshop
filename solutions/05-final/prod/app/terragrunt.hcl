include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "${get_repo_root()}/modules/app"
}

# app cannot be planned until hello has been applied, unless we give
# Terragrunt some mock outputs to use for the dry run.
dependency "hello" {
  config_path = "../hello"

  mock_outputs = {
    name = "mock-hello"
  }

  mock_outputs_allowed_terraform_commands = ["validate", "plan"]
}

inputs = {
  prefix = dependency.hello.outputs.name
}
