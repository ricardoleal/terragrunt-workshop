# A stand-in for a real network module. No AWS: a random pet name
# pretends to be the network id. Enough to demonstrate the
# `dependency` block, which needs real outputs to pass between stacks.

variable "name" {
  description = "Name for the network."
  type        = string
}

variable "env" {
  description = "Environment name. Terragrunt injects this for every unit."
  type        = string
}

variable "cidr" {
  description = "CIDR block, e.g. 10.0.0.0/16."
  type        = string
}

resource "random_pet" "this" {
  prefix = var.name
  length = 1
}

output "id" {
  description = "The network id."
  value       = "vpc-${random_pet.this.id}"
}

output "cidr" {
  description = "The network CIDR."
  value       = var.cidr
}
