#!/bin/bash
# Deploys one stage of the quoting build to an org.
#   bash scripts/quote-deploy.sh <org-alias> labor   labor lines calculate however they are inserted (QuoteLaborService, the QuoteLineItem trigger)
#   bash scripts/quote-deploy.sh <org-alias> grid    the Quote Cost Grid (screen, change history object, tab, button action, permission set)
#   bash scripts/quote-deploy.sh <org-alias> all     both together
# Run "labor" first, or "all". Add --check to validate and run the tests without deploying anything.
# The grid needs the labor stage: "grid --check" only passes in an org where "labor" is already deployed.
# To check an org that has neither, use "all --check".
set -eu
ORG=$1; STAGE=$2; CHECK=${3:-}
[ "$STAGE" = "labor" ] || [ "$STAGE" = "grid" ] || [ "$STAGE" = "all" ] || { echo "Stage must be labor, grid or all"; exit 1; }
SANDBOX=$(sf data query --target-org "$ORG" --result-format csv --query "SELECT IsSandbox FROM Organization" 2>/dev/null | tail -n 1)
[ "$SANDBOX" = "true" ] || [ "$SANDBOX" = "false" ] || { echo "Could not reach org '$ORG'"; exit 1; }
if [ "$SANDBOX" = "false" ] && [ -z "$CHECK" ] && [ "${I_UNDERSTAND_THIS_IS_PRODUCTION:-}" != "yes" ]; then
  echo "STOP: '$ORG' is PRODUCTION. Rerun with I_UNDERSTAND_THIS_IS_PRODUCTION=yes in front of the command, or add --check to validate only."; exit 1
fi
if [ "$STAGE" = "labor" ]; then
  TESTS="--tests QuoteLaborServiceTest --tests QuoteLineApiTest --tests AddModifyProductsControllerTest --tests QuoteLineItemTriggerTest --tests QLICreateControllerTest"
elif [ "$STAGE" = "grid" ]; then
  TESTS="--tests QuoteGridControllerTest --tests QuoteLaborServiceTest"
else
  TESTS="--tests QuoteGridControllerTest --tests QuoteLaborServiceTest --tests QuoteLineApiTest --tests AddModifyProductsControllerTest --tests QuoteLineItemTriggerTest --tests QLICreateControllerTest"
fi
DRY=""; [ "$CHECK" = "--check" ] && DRY="--dry-run"
echo "Deploying quoting stage '$STAGE' to $ORG ($([ "$SANDBOX" = "true" ] && echo sandbox || echo PRODUCTION))${DRY:+, validate only}..."
sf project deploy start --target-org "$ORG" --manifest "manifest/quote-$STAGE.xml" --test-level RunSpecifiedTests $TESTS $DRY --wait 60
