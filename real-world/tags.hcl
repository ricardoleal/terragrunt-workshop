locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals.project
}

inputs = {
  tags = {
    Project = local.project
  }
}
