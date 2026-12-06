terraform {
  backend "s3" {
    bucket       = "fullstack-starter-bucket-774305588454"
    key          = "bootstrap/terraform.tfstate"
    region       = "ap-southeast-1"
    encrypt      = true
    use_lockfile = true
  }
}
