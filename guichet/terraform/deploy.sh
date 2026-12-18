#!/usr/bin/env bash
# Déploie les services Guichet sur le cluster avec les images de ghcr.io.
#
# Usage : ./deploy.sh [tag] [service...]
#   ./deploy.sh 0.4.0                       -> supervision + kafka + les 4 services
#   ./deploy.sh 0.4.0 payment               -> seulement le paiement
#   CONFIRM=1 ./deploy.sh 0.4.0             -> demande « yes » avant chaque apply
#
# Secrets lus dans .env (copier .env.example) :
#   STRIPE_SECRET_KEY      clé Stripe de TEST (sk_test_...), requise pour payment
#   STRIPE_WEBHOOK_SECRET  optionnel (whsec_...)
#   REGISTRY_TOKEN         optionnel (packages GitHub privés)

# Lancé avec `sh` (dash sur Ubuntu) : on se relance avec bash.
if [ -z "${BASH_VERSION:-}" ]; then exec bash "$0" "$@"; fi
# Root changerait de kubeconfig, d'état Terraform et de VM Vagrant.
if [ "$(id -u)" -eq 0 ]; then echo "Ne pas lancer avec sudo." >&2; exit 1; fi

set -euo pipefail

TAG="${1:-0.1.0}"
shift || true
SERVICES=("$@")
# Kafka d'abord (les services s'y connectent), le front en dernier.
[[ ${#SERVICES[@]} -eq 0 ]] && SERVICES=(supervision kafka catalogue reservation payment front)

# Projets d'infrastructure : images officielles, pas de tag Guichet.
is_infra() { [[ "$1" == "kafka" || "$1" == "supervision" ]]; }

OWNER="ozawakyo"
REGISTRY="ghcr.io"
HERE="$(cd "$(dirname "$0")" && pwd)"
VAGRANT_DIR="${HERE}/../.."

# --- Secrets : lus dans .env (à côté du script), jamais affichés ------------
# Voir .env.example. Les variables déjà exportées dans le shell sont prioritaires.
ENV_FILE="${HERE}/.env"
if [[ -f "${ENV_FILE}" ]]; then
  # Lecture ligne à ligne (pas de `source` : le fichier n'est jamais exécuté).
  while IFS='=' read -r key value || [[ -n "${key}" ]]; do
    key="${key//[[:space:]]/}"
    [[ -z "${key}" || "${key}" == \#* ]] && continue
    value="${value%$'\r'}"
    value="${value#\"}"; value="${value%\"}"
    value="${value#\'}"; value="${value%\'}"
    case "${key}" in
      STRIPE_SECRET_KEY)     : "${TF_VAR_stripe_secret_key:=${value}}" ;;
      STRIPE_WEBHOOK_SECRET) : "${TF_VAR_stripe_webhook_secret:=${value}}" ;;
      REGISTRY_TOKEN)        : "${TF_VAR_registry_token:=${value}}" ;;
    esac
  done < "${ENV_FILE}"
fi

# Token de registre : vide = packages publics (pas de secret de registre).
if [[ -n "${TF_VAR_registry_token:-}" ]]; then
  export TF_VAR_registry_token
else
  unset TF_VAR_registry_token
fi

# Webhook Stripe : optionnel.
if [[ -n "${TF_VAR_stripe_webhook_secret:-}" ]]; then
  export TF_VAR_stripe_webhook_secret
fi

# Clé Stripe : obligatoire seulement si on déploie le service payment.
if [[ " ${SERVICES[*]} " == *" payment "* ]]; then
  case "${TF_VAR_stripe_secret_key:-}" in
    sk_test_*|rk_test_*) export TF_VAR_stripe_secret_key ;;
    sk_live_*|rk_live_*) echo "Clé Stripe LIVE refusée : utilisez une clé de test." >&2; exit 1 ;;
    "") echo "STRIPE_SECRET_KEY manquante : copiez .env.example en .env et remplissez-la." >&2; exit 1 ;;
    *) echo "STRIPE_SECRET_KEY invalide (attendu : sk_test_...)." >&2; exit 1 ;;
  esac
fi

# --- Vérifie que chaque image existe sur ghcr.io avant de déployer --------
check_image() {
  local repo="${OWNER}/guichet-$1" bearer code
  # Jeton de lecture ghcr.io : anonyme pour un package public, sinon avec le
  # token (passé via stdin --config - pour ne pas apparaître dans `ps`).
  bearer=$( { [[ -n "${TF_VAR_registry_token:-}" ]] \
      && printf 'user = "%s:%s"\n' "${OWNER}" "${TF_VAR_registry_token}"; } \
    | curl -fsS --config - "https://${REGISTRY}/token?scope=repository:${repo}:pull" \
    | sed -n 's/.*"token":"\([^"]*\)".*/\1/p') || true
  if [[ -z "${bearer}" ]]; then
    echo "  ✗ ${repo} : accès refusé (package privé sans token valide, ou package inexistant)" >&2
    return 1
  fi
  code=$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer ${bearer}" \
    -H "Accept: application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.v2+json, application/vnd.oci.image.manifest.v1+json" \
    "https://${REGISTRY}/v2/${repo}/manifests/${TAG}")
  if [[ "${code}" != "200" ]]; then
    echo "  ✗ ${REGISTRY}/${repo}:${TAG} introuvable (HTTP ${code}). La GitHub Action a-t-elle tourné pour le tag v${TAG} ?" >&2
    return 1
  fi
  echo "  ✓ ${REGISTRY}/${repo}:${TAG}"
}

echo "==> Vérification des images"
ok=1
for svc in "${SERVICES[@]}"; do
  [[ -d "${HERE}/${svc}" ]] || { echo "  ✗ service inconnu : ${svc}" >&2; ok=0; continue; }
  is_infra "${svc}" && continue   # images officielles (Kafka, Prometheus)
  check_image "${svc}" || ok=0
done
[[ ${ok} -eq 1 ]] || exit 1

# --- Déploiement, un projet Terraform à la fois ----------------------------
# Sans confirmation par défaut. CONFIRM=1 pour relire chaque plan et taper « yes ».
APPLY_ARGS=(-input=false)
[[ "${CONFIRM:-0}" == "1" ]] || APPLY_ARGS+=(-auto-approve)

for svc in "${SERVICES[@]}"; do
  echo
  echo "==> Déploiement de ${svc} (${TAG})"
  terraform -chdir="${HERE}/${svc}" init -input=false >/dev/null
  if is_infra "${svc}"; then
    terraform -chdir="${HERE}/${svc}" apply "${APPLY_ARGS[@]}"
  else
    terraform -chdir="${HERE}/${svc}" apply "${APPLY_ARGS[@]}" \
      -var "image=${REGISTRY}/${OWNER}/guichet-${svc}:${TAG}"
  fi
done

# --- État final -------------------------------------------------------------
echo
echo "==> Pods Guichet"
(cd "${VAGRANT_DIR}" && vagrant ssh master1 -c \
  "kubectl get pods -A -l app.kubernetes.io/part-of=guichet -o wide" 2>/dev/null) || true

echo
echo "Front      : http://172.16.119.11:30080"
echo "Prometheus : http://172.16.119.10:30090"
echo "Grafana    : http://172.16.119.10:30091  (admin / mot de passe :"
echo "             terraform -chdir=${HERE}/supervision output -raw grafana_admin_password)"
