variable "prefix" {
  description = "Prefix for the generated pet name, usually a dependency output."
  type        = string
}

variable "env" {
  description = "Environment name. Terragrunt injects this for every unit."
  type        = string
}

resource "random_pet" "this" {
  prefix = var.prefix
  length = 1
}

output "name" {
  value = random_pet.this.id
}

output "env" {
  value = var.env
}
