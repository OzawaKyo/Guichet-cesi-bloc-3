#!/usr/bin/env bash
# Construit l'image Docker d'un service et l'importe dans containerd sur les
# workers du cluster (pas de registre d'images : l'image est copiée par SSH).
#
# Usage : ./load-image.sh <catalogue|reservation|payment|front> [tag]
#   ex. : ./load-image.sh catalogue 0.1.0
set -euo pipefail

SERVICE="${1:?Usage: $0 <catalogue|reservation|payment|front> [tag]}"
TAG="${2:-0.1.0}"
IMAGE="guichet/${SERVICE}:${TAG}"

HERE="$(cd "$(dirname "$0")" && pwd)"
CONTEXT="${HERE}/../${SERVICE}"
VAGRANT_DIR="${HERE}/../.."          # dossier contenant le Vagrantfile
declare -A WORKERS=([worker1]=172.16.119.11 [worker2]=172.16.119.12)

[[ -f "${CONTEXT}/Dockerfile" ]] || { echo "Pas de Dockerfile dans ${CONTEXT}" >&2; exit 1; }

echo "==> Build de ${IMAGE}"
docker build -t "${IMAGE}" "${CONTEXT}"

for node in "${!WORKERS[@]}"; do
  echo "==> Import de ${IMAGE} sur ${node} (${WORKERS[$node]})"
  docker save "${IMAGE}" | ssh -q \
    -i "${VAGRANT_DIR}/.vagrant/machines/${node}/vmware_desktop/private_key" \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
    "vagrant@${WORKERS[$node]}" "sudo ctr -n k8s.io images import -"
done

echo "==> ${IMAGE} disponible sur les workers"
