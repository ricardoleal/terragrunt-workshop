locals {
  name     = "prod"
  vpc_cidr = "10.43.0.0/16"
}

inputs = {
  tags = {
    Environment = local.name
  }
}
