#!/bin/bash
# Deploys one stage of the account merge build to an org.
#   bash scripts/golive-deploy.sh <org-alias> build    the two customer number fields, the four business ticks, the permission set
#   bash scripts/golive-deploy.sh <org-alias> switch   the opportunity and quote Customer Number formulas, the award check, the test classes
# Run "build", then fill the fields (golive_fill.py), then "switch". Add --check to validate without deploying.
set -eu
ORG=$1; STAGE=$2; CHECK=${3:-}
[ -f "manifest/golive-$STAGE.xml" ] || { echo "Stage must be build or switch"; exit 1; }
SANDBOX=$(sf data query --target-org "$ORG" --result-format csv --query "SELECT IsSandbox FROM Organization" 2>/dev/null | tail -n 1)
[ "$SANDBOX" = "true" ] || [ "$SANDBOX" = "false" ] || { echo "Could not reach org '$ORG'"; exit 1; }
if [ "$SANDBOX" = "false" ] && [ -z "$CHECK" ] && [ "${I_UNDERSTAND_THIS_IS_PRODUCTION:-}" != "yes" ]; then
  echo "STOP: '$ORG' is PRODUCTION. Rerun with I_UNDERSTAND_THIS_IS_PRODUCTION=yes in front of the command, or add --check to validate only."; exit 1
fi
TESTS=""
[ "$STAGE" = "switch" ] && TESTS="--test-level RunSpecifiedTests --tests OpportunityTriggerTest --tests QuoteTriggerTest --tests QuoteTriggerHandlerTest --tests QuoteLineItemTriggerTest"
DRY=""; [ "$CHECK" = "--check" ] && DRY="--dry-run"
echo "Deploying stage '$STAGE' to $ORG ($([ "$SANDBOX" = "true" ] && echo sandbox || echo PRODUCTION))${DRY:+, validate only}..."
sf project deploy start --target-org "$ORG" --manifest "manifest/golive-$STAGE.xml" $TESTS $DRY --wait 60
[ "$STAGE" = "build" ] && [ -z "$DRY" ] && sf org assign permset --name Account_Merge_Build_Access --target-org "$ORG" || true
