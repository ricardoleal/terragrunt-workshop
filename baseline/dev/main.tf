# This is plain Terraform, with no Terragrunt involved.
# It is deliberately a little different from ../prod/main.tf.
# Compare the two files in the tutorial and see how long it takes you
# to spot the differences.

terraform {
  required_version = ">= 1.6"

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  backend "local" {
    path = "terraform.tfstate"
  }
}

provider "random" {}

resource "random_pet" "this" {
  prefix = "hello"
  length = 2
}

output "name" {
  value = random_pet.this.id
}
