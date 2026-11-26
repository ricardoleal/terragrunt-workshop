# A stand-in for a real subnet module. It consumes the vpc output,
# which is exactly what the `dependency` block wires up in
# subnet/terragrunt.hcl.

variable "name" {
  description = "Name for the subnet."
  type        = string
}

variable "vpc_id" {
  description = "Network this subnet lives in, usually a dependency output."
  type        = string
}

variable "cidr" {
  description = "CIDR block, e.g. 10.0.1.0/24."
  type        = string
}

resource "random_pet" "this" {
  prefix = var.name
  length = 1
}

output "id" {
  description = "The subnet id, shown inside its network."
  value       = "subnet-${random_pet.this.id}-in-${var.vpc_id}"
}
