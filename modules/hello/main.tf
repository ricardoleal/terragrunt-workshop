variable "name" {
  description = "Prefix for the generated pet name."
  type        = string
}

variable "env" {
  description = "Environment name. Terragrunt injects this for every unit."
  type        = string
}

resource "random_pet" "this" {
  prefix = var.name
  length = 2
}

output "name" {
  description = "The generated name."
  value       = random_pet.this.id
}

output "env" {
  description = "Which environment this unit was deployed to."
  value       = var.env
}
