include "backend" {
  path = find_in_parent_folders("backend.hcl")
}

include "tags" {
  path           = find_in_parent_folders("tags.hcl")
  merge_strategy = "deep"
}

include "environment" {
  path           = find_in_parent_folders("environment.hcl")
  merge_strategy = "deep"
}

include "region" {
  path           = find_in_parent_folders("region.hcl")
  merge_strategy = "deep"
  expose         = true
}

terraform {
  source = "tfr:///terraform-aws-modules/route53/aws?version=6.5.1"
}

inputs = {
  name = "${include.region.locals.prefix}.${include.region.locals.dns_name}"
  records = {
    app = {
      name    = "app"
      type    = "A"
      ttl     = 300
      records = ["203.0.113.10"]
    }
  }
}
