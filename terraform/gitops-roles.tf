# AWS access for the backup jobs in this repo. Copy this file into the cluster/ folder of prod's copy of
# https://github.com/atkaridarshan-org/terraform-aws-platform/tree/v0.3.0/examples/complete and apply it.
# The example already has the roles of the add-ons.

# Each job may only add files under its own prefix: not read, list or delete.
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
  source   = "git::https://github.com/atkaridarshan-org/terraform-aws-platform.git//modules/irsa-role?ref=v0.3.0"
  for_each = local.gitops_backups

  name              = "${var.name}-backup-${each.key}"
  oidc_provider_arn = module.cluster.oidc_provider_arn
  namespace         = each.value
  service_account   = "${each.key}-backup"
  policy_json       = data.aws_iam_policy_document.gitops_backup[each.key].json
}
