# Also plain Terraform. Almost identical to ../dev/main.tf.
# Copying this file is how most teams start, and how most teams
# slowly drift apart.

terraform {
  required_version = ">= 1.6"

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
  }

  backend "local" {
    path = "terraform.tfstate"
  }
}

provider "random" {}

resource "random_pet" "this" {
  prefix = "hello"
  length = 3
}

output "name" {
  value = random_pet.this.id
}
