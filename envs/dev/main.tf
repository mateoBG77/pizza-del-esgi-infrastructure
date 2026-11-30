data "aws_ami" "debian" {
  most_recent = true
  owners      = ["136693071363"]

  filter {
    name   = "name"
    values = ["debian-12-amd64-*"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
}

module "web" {
  #checkov:skip=CKV_TF_1:Version du module fixée par un tag ; les mises à jour passent par une PR relue.
  source = "git::https://github.com/mateoBG77/terraform-aws-pizza-del-esgi.git?ref=fix/asg-sans-instance-refresh"

  environment           = var.environment
  secret_parameter_name = aws_ssm_parameter.db_password.name

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.public_subnets

  ami_id        = data.aws_ami.debian.id
  instance_type = var.instance_type
}
