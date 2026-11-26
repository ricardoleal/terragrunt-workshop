# The "tour mirror": a module with no resources at all. It only echoes
# back the `values` map that the terragrunt.hcl computed, so
# `terragrunt output values` shows every function result at once.

variable "env" {
  description = "Environment name. Terragrunt injects this for every unit."
  type        = string
}

variable "values" {
  description = "One value per function or function group shown in the tour."
  type        = any
}

output "env" {
  description = "Echo of the injected environment."
  value       = var.env
}

output "values" {
  description = "Everything the tour computed."
  value       = var.values
}
