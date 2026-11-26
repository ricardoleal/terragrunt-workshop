# The smallest module in the tour: one random name, two inputs.
# Stops 1 and 2 use it to show that a unit is just a folder with a
# terragrunt.hcl — the include and read_terragrunt_config lines are the
# only reason the unit needs no paths of its own.

variable "name" {
  description = "Base name for the resource."
  type        = string
}

variable "env" {
  description = "Environment name. Terragrunt injects this for every unit."
  type        = string
}

resource "random_pet" "this" {
  prefix = "${var.env}-${var.name}"
  length = 1
}

output "name" {
  description = "The generated name. Changes when env changes."
  value       = random_pet.this.id
}
