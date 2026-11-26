locals {
  live_project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  stack_base   = "stk-${trim(substr(local.live_project.project, 0, min(6, length(local.live_project.project))), "-")}"
  project      = local.stack_base == local.live_project.project ? "${local.stack_base}-x" : local.stack_base
  dns_name     = local.live_project.dns_name
}
