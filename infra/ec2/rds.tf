data "aws_subnets" "database" {
  filter {
    name   = "vpc-id"
    values = [data.aws_subnet.public.vpc_id]
  }
  filter {
    name   = "default-for-az"
    values = ["true"]
  }
}

resource "aws_db_subnet_group" "pccc" {
  name       = "pccc"
  subnet_ids = data.aws_subnets.database.ids
}

resource "aws_security_group" "rds" {
  name_prefix = "pccc-postgres-"
  vpc_id      = data.aws_subnet.public.vpc_id
}

resource "aws_vpc_security_group_ingress_rule" "rds_from_web" {
  security_group_id            = aws_security_group.rds.id
  referenced_security_group_id = aws_security_group.web.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_db_instance" "pccc" {
  identifier                  = "pccc"
  db_name                     = "pccc"
  engine                      = "postgres"
  engine_version              = "17"
  instance_class              = "db.t4g.micro"
  username                    = "pccc_owner"
  manage_master_user_password = true
  allocated_storage           = 20
  storage_type                = "gp3"
  storage_encrypted           = true
  multi_az                    = false
  availability_zone           = data.aws_subnet.public.availability_zone
  publicly_accessible         = false
  db_subnet_group_name        = aws_db_subnet_group.pccc.name
  vpc_security_group_ids      = [aws_security_group.rds.id]
  backup_retention_period     = 7
  deletion_protection         = true
  final_snapshot_identifier   = "pccc-final"
  copy_tags_to_snapshot       = true
  lifecycle {
    prevent_destroy = true
  }
}

output "rds_host" {
  value = aws_db_instance.pccc.address
}
