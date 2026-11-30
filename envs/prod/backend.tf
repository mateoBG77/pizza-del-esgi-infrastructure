terraform {
  backend "s3" {
    bucket       = "pizza-del-esgi-tfstate-ths"
    key          = "pizza-del-esgi/prod/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}
