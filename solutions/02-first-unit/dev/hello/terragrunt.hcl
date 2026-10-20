terraform {
  source = "${get_repo_root()}/modules/hello"
}

inputs = {
  name = "hello"
  env  = "dev"
}
