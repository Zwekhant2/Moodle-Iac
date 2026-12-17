# Deployment and recovery

## Prepare a fresh sandbox

Use a separate AWS account or isolated environment with no conflicting moodle-dev resources or exports. This revision changes storage, credentials, the database version and the public URL. Do not apply it over an existing installation. Rotate any credentials used from the original coursework before reuse of the environment.

1. Choose eu-north-1. Confirm MySQL 8.4 availability for the chosen instance class, two supported zones, a public Route 53 zone, an unused hostname and an issued regional ACM certificate covering it. Prepare a private regional template bucket without dots in the name.
2. Create the GitHub environment **aws-dev** with review protection and restrict it to main. Configure the AWS OIDC role for audience **sts.amazonaws.com** and subject **repo:Zwekhant2/Moodle-Iac:environment:aws-dev**. Allow two-hour sessions. Scope access to release uploads, CloudFormation and the resources in the templates, including named roles and passing the EC2 role. Review permissions before launching.
3. Set environment variables in GitHub Actions under **Variables**. Supply AWS_ROLE_ARN, TEMPLATE_BUCKET, HOSTED_ZONE (zone ID), DOMAIN (hostname only), CERTIFICATE_ARN and ALERT_EMAIL. Optional MIN_NODES accepts 1 or 2 and MULTI_AZ accepts true or false.
4. Pushes and pull requests run offline checks. Manual dispatch from main also runs the deployment job. It uploads release-specific templates, deploys the parent and checks for a login form over HTTPS. This creates billable resources. If the smoke test fails after stack creation the stack remains active.
5. Confirm the SNS subscription. Inspect target health, CloudFormation signals and dashboard data. Retrieve the initial admin password privately from the secret referenced by the AdminSecret output and change it on login. Verify a course upload survives instance replacement in a disposable environment. Use Session Manager for diagnostics. Review cloud-init logs privately.

## Operational checks

**No healthy targets.** CloudWatch sends an SNS alert if the load balancer reports no healthy targets or lacks samples for three consecutive minutes. Confirm the subscription, check target health reasons and review the instance bootstrap signals. If EFS is unavailable, inspect mount targets and NFS security groups before replacing instances. Verify recovery with the HTTPS login page and the alarm returning to OK.

The readiness endpoint checks shared storage availability. Verify database-backed login separately. The application download tracks Moodle 4.5 updates. Pin and verify release artifacts before a long-lived rollout. Test installation and upgrades in staging. NFS traffic currently uses the private network without transport encryption.

For a small performance sample, run python scripts/benchmark.py. It times ten offline infrastructure checks. Record real deployment duration from stack events and real login latency separately if testing an authorized staging environment. Avoid publishing estimates as measurements.

## Recovery rehearsal

The nightly 02:15 UTC job streams filedir to the archive bucket under backups/YYYY-MM-DD.tar.gz. Inspect archive freshness and test readability. S3 current versions expire after 90 days and noncurrent versions after 30. A file archive alone cannot restore Moodle.

For an isolated recovery test, record a sample course ID, upload checksum and timestamp. Confirm EFS recovery points and RDS automated backups exist. Restore a matching RDS point and EFS recovery point into an isolated network. Use a separate recovery host with the matching Moodle release, restored database endpoint, matching application credentials and a separate test hostname. Keep scheduled tasks and outbound email disabled. Validate login, course metadata and download checksum. Record elapsed recovery time and the newest recovered transaction. Independent backups can be inconsistent. Quiesce writes for a coordinated recovery point when necessary. The fresh-install workflow does not automate this restore.

## Rollback and cleanup

Inspect failed child stack events before retrying. Do not rerun an incomplete database installation blindly. Review database compatibility before reverting application code. To retire the sandbox, verify the AWS account, region and backups, then delete the parent moodle-dev in CloudFormation and monitor its children. Review retained EFS storage, S3 archives and versions, database snapshots, AWS Backup recovery points, template objects and any pre-existing DNS or IAM resources separately. Retained resources can continue to incur charges.

## Local timing record

Ten runs of the offline validation suite in the development workspace took a median of 1.32 seconds and a maximum of 1.64 seconds. These timings include lint, contract checks and the simulated archive drill. They measure developer feedback time only.
