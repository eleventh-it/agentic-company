data "aws_caller_identity" "current" {}

locals {
  name_prefix = "agentic-company-${var.environment}"

  tags = {
    Project     = "agentic-company"
    Environment = var.environment
    ManagedBy   = "terraform"
  }

  # Cross-region inference profiles route requests to sibling regions, so the
  # foundation model ARN can't be pinned to a single region.
  bedrock_invoke_resources = [
    "arn:aws:bedrock:*::foundation-model/*",
    "arn:aws:bedrock:${var.bedrock_region}:${data.aws_caller_identity.current.account_id}:inference-profile/*",
    "arn:aws:bedrock:${var.bedrock_region}:${data.aws_caller_identity.current.account_id}:application-inference-profile/*",
    "arn:aws:bedrock:${var.bedrock_region}:${data.aws_caller_identity.current.account_id}:guardrail/*",
  ]
}

resource "aws_iam_user" "n8n" {
  name = "${local.name_prefix}-n8n"
  tags = local.tags
}

resource "aws_iam_access_key" "n8n" {
  user = aws_iam_user.n8n.name
}

data "aws_iam_policy_document" "n8n_bedrock" {
  statement {
    sid    = "ListBedrockModels"
    effect = "Allow"
    actions = [
      "bedrock:ListFoundationModels",
      "bedrock:GetFoundationModel",
      "bedrock:ListInferenceProfiles",
      "bedrock:GetInferenceProfile",
    ]
    resources = ["*"]
  }

  statement {
    sid    = "InvokeBedrock"
    effect = "Allow"
    actions = [
      "bedrock:InvokeModel",
      "bedrock:InvokeModelWithResponseStream",
      "bedrock:Converse",
      "bedrock:ConverseStream",
      "bedrock:ApplyGuardrail",
    ]
    resources = local.bedrock_invoke_resources
  }

  # Bedrock checks the caller's Marketplace subscription for models served
  # through Marketplace. Read-only: subscribing stays an admin action.
  statement {
    sid       = "ViewMarketplaceSubscriptions"
    effect    = "Allow"
    actions   = ["aws-marketplace:ViewSubscriptions"]
    resources = ["*"]
  }
}

resource "aws_iam_user_policy" "n8n_bedrock" {
  name   = "bedrock-invoke"
  user   = aws_iam_user.n8n.name
  policy = data.aws_iam_policy_document.n8n_bedrock.json
}
