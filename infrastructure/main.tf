data "aws_caller_identity" "current" {}

locals {
  name_prefix = "agentic-company-${var.environment}"

  # Every SecureString under this path becomes an environment variable of the
  # Hermes container, named after the last path segment
  # (e.g. .../env/ANTHROPIC_API_KEY). Values are set outside Terraform so no
  # secret ends up in the state.
  ssm_env_path = "/agentic-company/${var.environment}/hermes/env"
}

# --- Network ---------------------------------------------------------------
# Default VPC, public subnet for outbound traffic (image pulls, LLM APIs, SSM).
# No inbound rule at all: the web UI is reached through an SSM port forward.

data "aws_vpc" "default" {
  default = true
}

data "aws_subnet" "default" {
  vpc_id            = data.aws_vpc.default.id
  availability_zone = var.availability_zone
  default_for_az    = true
}

resource "aws_security_group" "hermes" {
  name        = "${local.name_prefix}-hermes"
  description = "Hermes Agent host: no inbound, all outbound"
  vpc_id      = data.aws_vpc.default.id

  egress {
    description      = "All outbound"
    from_port        = 0
    to_port          = 0
    protocol         = "-1"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = ["::/0"]
  }

  tags = { Name = "${local.name_prefix}-hermes" }
}

# --- IAM -------------------------------------------------------------------

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "hermes" {
  name               = "${local.name_prefix}-hermes"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.hermes.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

data "aws_iam_policy_document" "hermes_env" {
  statement {
    sid     = "ReadHermesEnv"
    actions = ["ssm:GetParametersByPath", "ssm:GetParameters", "ssm:GetParameter"]
    resources = [
      "arn:aws:ssm:${var.region}:${data.aws_caller_identity.current.account_id}:parameter${local.ssm_env_path}",
      "arn:aws:ssm:${var.region}:${data.aws_caller_identity.current.account_id}:parameter${local.ssm_env_path}/*",
    ]
  }
}

resource "aws_iam_role_policy" "hermes_env" {
  name   = "read-hermes-env"
  role   = aws_iam_role.hermes.id
  policy = data.aws_iam_policy_document.hermes_env.json
}

resource "aws_iam_instance_profile" "hermes" {
  name = "${local.name_prefix}-hermes"
  role = aws_iam_role.hermes.name
}

# --- Storage ---------------------------------------------------------------
# Hermes keeps everything in /opt/data. It lives on its own volume so the
# instance can be replaced (new image, new AMI) without losing it.

resource "aws_ebs_volume" "hermes_data" {
  availability_zone = var.availability_zone
  size              = var.data_volume_size_gb
  type              = "gp3"
  encrypted         = true

  tags = { Name = "${local.name_prefix}-hermes-data" }

  lifecycle {
    prevent_destroy = true
  }
}

# --- Instance --------------------------------------------------------------

data "aws_ssm_parameter" "al2023_ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "aws_instance" "hermes" {
  ami                    = data.aws_ssm_parameter.al2023_ami.value
  instance_type          = var.instance_type
  subnet_id              = data.aws_subnet.default.id
  vpc_security_group_ids = [aws_security_group.hermes.id]
  iam_instance_profile   = aws_iam_instance_profile.hermes.name

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
    encrypted   = true
  }

  user_data = templatefile("${path.module}/user_data.sh.tftpl", {
    region         = var.region
    hermes_image   = var.hermes_image
    ssm_env_path   = local.ssm_env_path
    data_volume_id = replace(aws_ebs_volume.hermes_data.id, "-", "")
  })
  user_data_replace_on_change = true

  tags = { Name = "${local.name_prefix}-hermes" }

  lifecycle {
    # A new AMI is published every few weeks; pick it up on purpose, not on
    # every apply.
    ignore_changes = [ami]
  }
}

resource "aws_volume_attachment" "hermes_data" {
  device_name                    = "/dev/sdf"
  volume_id                      = aws_ebs_volume.hermes_data.id
  instance_id                    = aws_instance.hermes.id
  stop_instance_before_detaching = true
}
