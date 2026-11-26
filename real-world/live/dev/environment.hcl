locals {
  name     = "dev"
  vpc_cidr = "10.42.0.0/16"
}

inputs = {
  tags = {
    Environment = local.name
  }
}
