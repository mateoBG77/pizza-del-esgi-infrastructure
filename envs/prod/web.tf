# appel du module de l'equipe

variable "instance_type" {
  description = "Type des instances web de cet environnement."
  type        = string
  default     = "t3.small"
}

# AMI Debian 12 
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
  #checkov:skip=CKV_TF_1:module de l equipe appele par tag de version (v1.0.0), comme le demande le cours ; changer de version = changer le tag dans une PR relue
  source = "git::https://github.com/mateoBG77/terraform-aws-pizza-del-esgi.git?ref=v1.0.0"

  environment           = var.environment
  secret_parameter_name = aws_ssm_parameter.db_password.name

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.public_subnets

  ami_id        = data.aws_ami.debian.id
  instance_type = var.instance_type
}

output "alb_dns_name" {
  description = "Adresse publique de la page de l'environnement."
  value       = module.web.alb_dns_name
}