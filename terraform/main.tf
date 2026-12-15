resource "aws_key_pair" "tally" {
  key_name   = "tally-terraform"
  public_key = var.ssh_public_key
}

# The rules are written inside the group, not as separate resources, so that a plan also
# shows rules that someone added by hand.
resource "aws_security_group" "tally" {
  name        = "tally"
  description = "Web and SSH access to Tally"

  ingress {
    description = "SSH, open because GitHub has no fixed address"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTP, which redirects to HTTPS"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTPS"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Anything out"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_instance" "tally" {
  # Ubuntu 26.04 for ARM, released 2026-12-11. Changing it means a new server.
  ami                    = "ami-0f0c6d8ce396b711c"
  instance_type          = "t4g.micro"
  key_name               = aws_key_pair.tally.key_name
  vpc_security_group_ids = [aws_security_group.tally.id]

  user_data = templatefile("${path.module}/setup-server.sh", {
    deploy_public_key = var.deploy_public_key
  })

  # AWS refuses to delete the server while this is on.
  disable_api_termination = true

  # The default, unlimited, charges extra for long periods of heavy CPU use.
  credit_specification {
    cpu_credits = "standard"
  }

  # Keep containers away from the server's AWS metadata.
  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 20
    encrypted   = true
  }

  tags = {
    Name = "tally"
  }

  lifecycle {
    # Terraform refuses any plan that would delete or replace the server.
    prevent_destroy = true
    # The script runs only on the first start, so editing it must not affect a running server.
    ignore_changes = [user_data]
  }
}

resource "aws_eip" "tally" {
  domain = "vpc"

  tags = {
    Name = "tally"
  }

  lifecycle {
    # A released address can't be relied on to come back.
    prevent_destroy = true
  }
}

resource "aws_eip_association" "tally" {
  count = var.attach_fixed_address ? 1 : 0

  allocation_id = aws_eip.tally.id
  instance_id   = aws_instance.tally.id
  # Take the address from the server that has it now.
  allow_reassociation = true
}
