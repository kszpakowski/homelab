# Homelab alerts

The vm-stack application reads the VMRule from the raw resources directory. VMAlert evaluates the homelab group every 30 seconds. Alertmanager groups events by alert name, namespace and severity, waits 15 seconds for the first notification and sends updates at one-minute intervals. An ongoing incident repeats every four hours. The incoming webhook determines the destination channel.

| Signal | Trigger | First checks |
| --- | --- | --- |
| ContainerStartFailure | Image, startup or crash-loop error sustained for 2 minutes, including init containers | Check pod events, registry permissions, image tag and previous logs. The 90-second lookback tolerates gaps during retries. |
| ContainerOOMKilled | Last termination was OOMKilled within 5 minutes | Inspect limits, working set and node evictions. Resolution means the event aged out. |
| WorkloadUnavailable | Deployment, StatefulSet or DaemonSet replica deficit for 4 minutes | Inspect probes and rollout history. A desired size of zero is valid. |
| PodUnschedulable | Pod not scheduled for 3 minutes | Check the scheduler events, requests, affinity and PVC bindings. |
| NodeUnhealthy | Node not Ready or reporting memory, PID or disk pressure for 1 minute | Inspect node conditions and evictions. |
| NodeMemoryLow | Less than 10% MemAvailable for 5 minutes | Compare actual usage, requests and limits. |
| VolumeSpaceLow | Less than 10% available on a PVC reporting positive capacity for 5 minutes | Check retention and expansion options. |
| MonitoringDataMissing | All node readiness or all node memory series missing for 3 minutes | Check scrape health, exporters and vmagent writes. |

The route also accepts selected stock warnings and critical alerts for failed jobs, long pending pods, storage, filesystem, queue loss, write errors and configuration reloads. Watchdog, InfoInhibitor and TargetDown stay out of Slack. The scheduler and controller-manager metrics endpoints currently fail scraping. Their TargetDown alerts remain visible inside the monitoring stack.

Kubernetes readiness does not test an end-to-end user journey. The stack cannot guarantee a notification if VMSingle, VMAlert, Alertmanager or cluster connectivity goes down. Use a separate external heartbeat monitor for that case. A cleared notification reports the end of the alert condition, not proof of application recovery.

## Deployment and rotation

1. Configure a dedicated Slack app with only the incoming-webhook scope. Authorize the webhook for the intended channel. Never paste the URL into Git, issue comments, command arguments or logs.
2. Run `scripts/seal-homelab-slack.sh` from a trusted terminal. The script encrypts the URL for the exact Secret name and namespace using the controller's public certificate. Commit only the resulting SealedSecret. When installing, sync it before enabling the Alertmanager receiver. Wait for the SealedSecret Synced condition.
3. Run `tests/alerts/check.sh` with Docker and yq v4. The tests use synthetic series and check routing without contacting Slack. Deploy through GitOps. Check the vm-stack sync status, VMAlert rule health, Alertmanager readiness and the Slack notification failure counter.
4. Send a short synthetic alert through the internal Alertmanager v2 API with alertgroup=homelab, severity=warning and an explicit test summary. Confirm both firing and resolved messages in the intended channel. During rotation revoke the old webhook after successful delivery. Revoke a leaked URL immediately.

Roll back the receiver change first. Wait until Alertmanager no longer mounts the Secret, then revert the SealedSecret and rules as needed. Never restore a revoked webhook. The default receiver discards unmatched notifications.
