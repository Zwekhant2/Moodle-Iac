#!/usr/bin/env bash
# Run only from a reviewed release. A separate bucket holds the nested templates.
set -euo pipefail
: "${AWS_REGION:?}" "${TEMPLATE_BUCKET:?}" "${HOSTED_ZONE:?}" "${DOMAIN:?}" "${CERTIFICATE_ARN:?}" "${ALERT_EMAIL:?}"
release="$(git rev-parse HEAD)-${GITHUB_RUN_ID:-$(date +%s)}-${GITHUB_RUN_ATTEMPT:-1}"
for template in task*/main.yaml; do
  aws s3 cp "$template" "s3://$TEMPLATE_BUCKET/$release/$template" --only-show-errors
done
aws cloudformation deploy --template-file master-stack/main.yaml \
  --stack-name moodle-dev --capabilities CAPABILITY_NAMED_IAM \
  --parameter-overrides TemplatesBucketName="$TEMPLATE_BUCKET" Release="$release" \
  HostedZoneId="$HOSTED_ZONE" Domain="$DOMAIN" CertificateArn="$CERTIFICATE_ARN" \
  AlertEmail="$ALERT_EMAIL" MinNodes="${MIN_NODES:-1}" MultiAZ="${MULTI_AZ:-false}"
curl --retry 5 --retry-all-errors --retry-delay 10 --max-time 20 -fsS "https://$DOMAIN/login/index.php" |
  grep -i 'name="username"' >/dev/null
