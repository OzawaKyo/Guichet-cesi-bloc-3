# ---------------------------------------------------------------------------
# Règles d'enregistrement Prometheus : disponibilité minute par minute.
#
# guichet:pod_ready:minute{service} vaut, chaque minute :
#   1  si au moins un pod du service a réussi sa sonde readiness ;
#   0  si aucun pod n'est prêt — y compris quand le service est arrêté (0 pod) :
#      ses métriques disparaissent, mais la minute compte quand même en panne ;
#   (rien) si le service n'existait pas encore (aucune trace depuis 1 jour) ou si
#      Prometheus vient de démarrer : ces minutes ne sont pas jugées.
#
# Calculée une fois par minute ici, la moyenne sur 30 jours reste légère pour
# Grafana et la salle de contrôle (au lieu de 43 200 points recalculés à chaque
# rafraîchissement).
# ---------------------------------------------------------------------------

locals {
  # Conteneur qui sert le parcours utilisateur (pas la base) de chaque service.
  availability_targets = {
    front        = { namespace = "guichet-front", container = "nginx" }
    catalogue    = { namespace = "guichet-catalogue", container = "catalogue" }
    reservation  = { namespace = "guichet-reservation", container = "reservation" }
    payment      = { namespace = "guichet-payment", container = "payment" }
    kafka        = { namespace = "guichet-kafka", container = "kafka" }
    notification = { namespace = "guichet-notification", container = "notification" }
  }

  ready_ok = {
    for k, t in local.availability_targets :
    k => "prober_probe_total{namespace=\"${t.namespace}\", container=\"${t.container}\", probe_type=\"Readiness\", result=\"successful\"}"
  }

  prometheus_rules = yamlencode({
    groups = [{
      name     = "guichet-disponibilite"
      interval = "1m"
      rules = [for k, ok in local.ready_ok : {
        record = "guichet:pod_ready:minute"
        labels = { service = k }
        expr = join(" ", [
          "(max(increase(${ok}[2m])) > bool 0)",
          "or (vector(0)",
          # Le service existait récemment : 0 pod prêt est une vraie panne.
          "and on() (count(last_over_time(${ok}[1d])) > 0)",
          # Prometheus tourne depuis plus de 3 min (sinon pas assez de mesures).
          "and on() (time() - max(process_start_time_seconds{job=\"prometheus\"}) > 180))",
        ])
      }]
    }]
  })
}
