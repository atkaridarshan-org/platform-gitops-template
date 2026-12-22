# Get notified about alerts

Alerts go nowhere for now: they are only visible in Alertmanager. To look at them:

```bash
kubectl -n monitoring port-forward svc/monitoring-alertmanager 9093
```

Then open <http://localhost:9093>.

Email through Amazon SNS and messages in Slack are both prepared as comments. Turn on one or both. Slack is the quicker one, because it needs nothing in AWS.

| Part | File |
|---|---|
| Who gets which alert, and the text of the messages | `platform/monitoring/values.yaml`, under `alertmanager` |
| The SNS topic, the email subscription and the IAM role | Yours to add to the `cluster` stack of your Terraform repo |

Alerts with severity `info` or `none` are never sent.

## Slack

1. In Slack, [create an app with an incoming webhook](https://api.slack.com/messaging/webhooks) for the channel. The webhook's address is a secret: whoever has it can post in the channel.
2. Store it. The command asks for the address, so that it does not end up in your shell history:

   ```bash
   printf 'Webhook address: '; read -rs url; echo
   printf %s "$url" | kubectl -n monitoring create secret generic alertmanager-slack --from-file=webhook-url=/dev/stdin
   unset url
   ```

3. In `platform/monitoring/values.yaml`, remove the comments from `alertmanagerSpec` and from `- name: notify` with its `slack_configs`. Leave `sns_configs` commented unless you also want email.
4. Set the channel's name, and change `receiver: 'null'` under `route` to `receiver: notify`.
5. Open a pull request. Argo CD applies it after the merge.

Create the Secret before merging. Alertmanager does not start without it.

## Email

1. If the AWS account requires a permissions boundary on roles, check that the boundary allows `sns:Publish`. If it does not, AWS refuses every message, and only the owner of the boundary can change that.
2. In the `cluster` stack of your Terraform repo, add an `aws_sns_topic`, an `aws_sns_topic_subscription` with your address, and a role with the `irsa-role` module that may only `sns:Publish` to that topic. The namespace is `monitoring` and the service account `monitoring-alertmanager`. Apply it.
3. AWS sends that address a link. Nothing arrives until someone opens it.
4. In `platform/monitoring/values.yaml`, remove the comments from `serviceAccount` and from `- name: notify` with its `sns_configs`. Fill in `role_arn` and `topic_arn` with the ARNs of the role and the topic, and the region.
5. Change `receiver: 'null'` under `route` to `receiver: notify`, and open a pull request.
6. After the merge, delete Alertmanager's pod once. It comes back by itself, now with the IAM role, which a pod gets only when it starts:

   ```bash
   kubectl -n monitoring delete pod alertmanager-monitoring-alertmanager-0
   ```

## Test it

Send a made-up alert. It arrives after about a minute:

```bash
kubectl -n monitoring exec alertmanager-monitoring-alertmanager-0 -c alertmanager -- \
  amtool alert add TestAlert severity=warning namespace=test \
  --annotation=summary="Test alert" --annotation=description="Please ignore" \
  --alertmanager.url=http://localhost:9093
```

If nothing arrives, the reason is in the log: `kubectl -n monitoring logs alertmanager-monitoring-alertmanager-0 -c alertmanager`.

## Turn it off

Set the receiver under `route` back to `'null'`.
