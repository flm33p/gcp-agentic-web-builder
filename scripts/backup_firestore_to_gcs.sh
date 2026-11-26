#!/usr/bin/env bash
# Manual $0/month Firestore export backup to GCS (replaces paid PITR).
# Usage: ./scripts/backup_firestore_to_gcs.sh <GCP_PROJECT_ID> <GCS_BUCKET_NAME> [DATABASE]

set -euo pipefail

if [ "$#" -lt 2 ]; then
  echo "Usage: $0 <GCP_PROJECT_ID> <GCS_BUCKET_NAME> [DATABASE]" >&2
  exit 1
fi

PROJECT_ID="$1"
BUCKET_NAME="$2"
DATABASE="${3:-(default)}"
TIMESTAMP="$(date -u +%Y%m%d-%H%M%S)"
OUTPUT_URI="gs://${BUCKET_NAME}/firestore-backups/${TIMESTAMP}"

echo "Exporting Firestore database '${DATABASE}' in project '${PROJECT_ID}' to '${OUTPUT_URI}'..."
gcloud firestore export "${OUTPUT_URI}" \
  --project "${PROJECT_ID}" \
  --database "${DATABASE}"

echo "Firestore backup exported successfully to ${OUTPUT_URI}"
