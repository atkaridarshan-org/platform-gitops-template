# AWS access for what this repo runs. Copy this file into the cluster/ folder of your copy of
# https://github.com/atkaridarshan-org/terraform-aws-platform/tree/v0.2.0/examples/complete and apply it.
# The load balancer controller, ExternalDNS and the autoscaler already have a role from the cluster module.

# Kargo looks for new images and Kyverno checks their signatures, so both read the registry.
data "aws_iam_policy_document" "registry_read" {
  statement {
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:DescribeImages",
      "ecr:DescribeRepositories",
      "ecr:GetDownloadUrlForLayer",
      "ecr:ListImages",
    ]
    resources = ["arn:aws:ecr:${var.region}:${var.account_id}:repository/${var.name}/*"]
  }
}

module "registry_reader_role" {
  source = "git::https://github.com/atkaridarshan-org/terraform-aws-platform.git//modules/irsa-role?ref=v0.2.0"
  for_each = {
    kargo   = "kargo-controller"
    kyverno = "kyverno-admission-controller"
  }

  name              = "${var.name}-registry-${each.key}"
  oidc_provider_arn = module.cluster.oidc_provider_arn
  namespace         = each.key
  service_account   = each.value
  policy_json       = data.aws_iam_policy_document.registry_read.json
}

# Database backup jobs. Each may only add files under its own prefix: not read, list or delete.
locals {
  # prefix in the bucket => the namespace the job runs in
  gitops_backups = {
    bookstore-mongodb  = "bookstore-prod"
    backstage-postgres = "platform-prod" # only used with optional/backstage
  }
}

data "aws_iam_policy_document" "gitops_backup" {
  for_each = local.gitops_backups

  statement {
    actions   = ["s3:PutObject"]
    resources = ["arn:aws:s3:::${var.name}-backups-${var.account_id}/${each.key}/*"]
  }
}

module "gitops_backup_role" {
  source   = "git::https://github.com/atkaridarshan-org/terraform-aws-platform.git//modules/irsa-role?ref=v0.2.0"
  for_each = local.gitops_backups

  name              = "${var.name}-backup-${each.key}"
  oidc_provider_arn = module.cluster.oidc_provider_arn
  namespace         = each.value
  service_account   = "${each.key}-backup"
  policy_json       = data.aws_iam_policy_document.gitops_backup[each.key].json
}
