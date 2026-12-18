"""Labo de pannes Guichet : couper / démarrer les composants et mesurer l'effet.

Bibliothèque standard Python uniquement (monté depuis une ConfigMap, pas d'image).
- Pilote les Deployments/StatefulSets listés dans TARGETS via l'API Kubernetes
  (compte de service limité à ces objets, voir lab.tf).
- Sonde de trafic : appelle le site comme un utilisateur (à travers le front),
  pour mesurer la disponibilité « vue du client », même quand un service coupé
  ne publie plus aucune métrique.
- /metrics au format Prometheus ; page « salle de contrôle » sur / (index.html),
  alimentée par /api/state (composants) et /api/series (graphiques, lus dans
  Prometheus avec une liste FIXE de requêtes : pas de relais ouvert).
"""

import json
import os
import ssl
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

SA_DIR = os.environ.get("SA_DIR", "/var/run/secrets/kubernetes.io/serviceaccount")
API = os.environ.get("K8S_API", "https://kubernetes.default.svc")
TARGETS = json.loads(os.environ["TARGETS"])
PROBES = json.loads(os.environ["PROBES"])
PORT = int(os.environ.get("PORT", "8080"))
TIMEOUT = float(os.environ.get("PROBE_TIMEOUT", "3"))
GRAFANA_URL = os.environ.get("GRAFANA_URL", "")
# SLI/SLO/SLA : définitions générées par Terraform depuis slo.tf (mêmes requêtes que Grafana).
SLO_DEFS = json.loads(os.environ.get("SLO_DEFS", '{"services": [], "sla": 0.99, "window_days": 30}'))
PROM_URL = os.environ.get("PROMETHEUS_URL", "http://prometheus:9090").rstrip("/")
BY_ID = {t["id"]: t for t in TARGETS}
PLURAL = {"deployment": "deployments", "statefulset": "statefulsets"}

lock = threading.Lock()
state = {t["id"]: {"desired": None, "ready": 0, "error": None} for t in TARGETS}
traffic = {"enabled": os.environ.get("TRAFFIC_ENABLED", "true") == "true",
           "rate": float(os.environ.get("TRAFFIC_RATE", "2"))}
probe_counts = {(p["id"], r): 0 for p in PROBES for r in ("ok", "error")}
probe_latency = {p["id"]: [0.0, 0] for p in PROBES}
probe_last = {p["id"]: None for p in PROBES}
# Compteurs initialisés à 0 : Prometheus voit le premier passage à 1.
actions = {(t["id"], a): 0 for t in TARGETS for a in ("stop", "start", "restart")}
journal = []


# --------------------------------------------------------------------------- Kubernetes

def _k8s(method, path, body=None, content_type="application/merge-patch+json"):
    with open(f"{SA_DIR}/token") as f:
        token = f.read().strip()
    ctx = ssl.create_default_context(cafile=f"{SA_DIR}/ca.crt") if API.startswith("https") else None
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(API + path, data=data, method=method)
    req.add_header("Authorization", f"Bearer {token}")
    if data is not None:
        req.add_header("Content-Type", content_type)
    with urllib.request.urlopen(req, context=ctx, timeout=5) as resp:
        return json.loads(resp.read())


def _path(t, sub=""):
    return f"/apis/apps/v1/namespaces/{t['namespace']}/{PLURAL[t['kind']]}/{t['name']}{sub}"


def refresh_state():
    for t in TARGETS:
        try:
            obj = _k8s("GET", _path(t))
            s = {"desired": obj["spec"].get("replicas", 0),
                 "ready": obj.get("status", {}).get("readyReplicas", 0) or 0, "error": None}
        except urllib.error.HTTPError as e:
            s = {"desired": None, "ready": 0, "error": "absent" if e.code == 404 else f"HTTP {e.code}"}
        except Exception as e:  # API injoignable
            s = {"desired": None, "ready": 0, "error": type(e).__name__}
        with lock:
            state[t["id"]] = s


def act(target_id, action):
    t = BY_ID.get(target_id)
    if t is None or action not in ("stop", "start", "restart"):
        raise ValueError("cible ou action inconnue")
    if action == "restart":
        now = datetime.now(timezone.utc).isoformat()
        _k8s("PATCH", _path(t), {"spec": {"template": {"metadata": {
            "annotations": {"kubectl.kubernetes.io/restartedAt": now}}}}})
    else:
        replicas = 0 if action == "stop" else t["replicas"]
        _k8s("PATCH", _path(t, "/scale"), {"spec": {"replicas": replicas}})
    label = {"stop": "coupé", "start": "démarré", "restart": "redémarré"}[action]
    with lock:
        actions[(target_id, action)] = actions.get((target_id, action), 0) + 1
        journal.insert(0, {"ts": int(time.time() * 1000), "target": target_id, "action": action,
                           "text": f"{t['group_label']} · {t['label']} {label}"})
        del journal[50:]


# --------------------------------------------------------------------------- sonde

def probe_once(p):
    start = time.monotonic()
    ok = False
    try:
        with urllib.request.urlopen(p["url"], timeout=TIMEOUT) as resp:
            ok = resp.status < 500
    except urllib.error.HTTPError as e:
        ok = e.code < 500  # 404 attendu pour la sonde paiement : le service a répondu
    except Exception:
        ok = False
    elapsed = time.monotonic() - start
    with lock:
        probe_counts[(p["id"], "ok" if ok else "error")] += 1
        probe_latency[p["id"]][0] += elapsed
        probe_latency[p["id"]][1] += 1
        probe_last[p["id"]] = {"ok": ok, "ms": round(elapsed * 1000)}


def probe_loop(p):
    while True:
        with lock:
            enabled, rate = traffic["enabled"], traffic["rate"]
        if enabled:
            probe_once(p)
        time.sleep(1 / max(rate, 0.1))


def state_loop():
    while True:
        refresh_state()
        time.sleep(2)


# --------------------------------------------------------------------------- graphiques

# Requêtes FIXES (aucune requête PromQL ne vient du navigateur).
# label = étiquette Prometheus qui nomme chaque courbe.
HTTP = 'http_server_requests_seconds_count{uri!~"/actuator.*"}'
SERIES = {
    "probe_avail": ("target", 'sum by (target) (rate(guichet_lab_probe_total{result="ok"}[30s]))'
                              ' / sum by (target) (rate(guichet_lab_probe_total[30s]))'),
    "probe_latency": ("target", "sum by (target) (rate(guichet_lab_probe_duration_seconds_sum[30s]))"
                                " / sum by (target) (rate(guichet_lab_probe_duration_seconds_count[30s]))"),
    "server_rps": ("app", f"sum by (app) (rate({HTTP}[1m]))"),
    "server_5xx": ("app", f'(sum by (app) (rate({HTTP[:-1]},status=~"5.."}}[1m])) or 0 * sum by (app) (rate({HTTP}[1m])))'
                          f" / sum by (app) (rate({HTTP}[1m]))"),
    "pods_ready": ("service", 'sum by (service) (guichet_lab_replicas{state="ready"})'),
    "kafka_lag": ("application", "max by (application) (kafka_consumer_fetch_manager_records_lag_max >= 0)"),
    "mails": ("result", "sum by (result) (increase(notification_emails_total[1m]))"),
}
_series_cache = {}


def _query_range(expr, start, end, step):
    qs = urllib.parse.urlencode({"query": expr, "start": start, "end": end, "step": step})
    with urllib.request.urlopen(f"{PROM_URL}/api/v1/query_range?{qs}", timeout=8) as resp:
        return json.loads(resp.read())["data"]["result"]


def series(minutes):
    minutes = minutes if minutes in (5, 15, 30, 60) else 15
    now = time.time()
    cached = _series_cache.get(minutes)
    if cached and now - cached[0] < 4:  # plusieurs onglets ouverts : une seule série de requêtes
        return cached[1]
    end = int(now)
    start = end - minutes * 60
    step = max(5, minutes * 60 // 180)

    def run(item):
        key, (label, expr) = item
        try:
            result = _query_range(expr, start, end, step)
            return key, {"series": [{
                "name": r["metric"].get(label, "?"),
                "points": [[int(t), None if v in ("NaN", "+Inf", "-Inf") else float(v)] for t, v in r["values"]],
            } for r in result]}
        except Exception as e:  # Prometheus injoignable : le graphique l'affiche
            return key, {"series": [], "error": type(e).__name__}

    with ThreadPoolExecutor(max_workers=len(SERIES)) as pool:
        charts = dict(pool.map(run, SERIES.items()))
    data = {"start": start, "end": end, "step": step, "charts": charts}
    _series_cache[minutes] = (now, data)
    return data


def _query(expr):
    qs = urllib.parse.urlencode({"query": expr})
    with urllib.request.urlopen(f"{PROM_URL}/api/v1/query?{qs}", timeout=15) as resp:
        result = json.loads(resp.read())["data"]["result"]
    if not result:
        return None  # aucune donnée (souvent : aucun trafic sur la fenêtre)
    v = float(result[0]["value"][1])
    return None if v != v else v  # NaN -> None


_slo_cache = [0.0, None]


def slo():
    """SLI de chaque service sur la fenêtre SLO et sur 1 h, budget restant, burn rate."""
    now = time.time()
    if _slo_cache[1] and now - _slo_cache[0] < 15:
        return _slo_cache[1]
    jobs = []
    for svc in SLO_DEFS["services"]:
        jobs += [(svc["id"], "sli", svc["sli"]), (svc["id"], "sli_1h", svc["sli_1h"]),
                 (svc["id"], "volume", svc["volume"])]
        if svc.get("latency"):
            jobs += [(svc["id"], "lat", svc["latency"]["sli"]), (svc["id"], "lat_1h", svc["latency"]["sli_1h"])]
        for i, extra in enumerate(svc.get("extras") or []):
            jobs.append((svc["id"], f"extra{i}", extra["expr"]))

    def run(job):
        sid, key, expr = job
        try:
            return sid, key, _query(expr), None
        except Exception as e:
            return sid, key, None, type(e).__name__

    values, errors = {}, set()
    with ThreadPoolExecutor(max_workers=12) as pool:
        for sid, key, value, error in pool.map(run, jobs):
            values[(sid, key)] = value
            if error:
                errors.add(error)

    services = []
    for svc in SLO_DEFS["services"]:
        sid, target = svc["id"], svc["slo"]
        sli, sli_1h = values.get((sid, "sli")), values.get((sid, "sli_1h"))
        allowed = 1 - target
        services.append({
            "id": sid, "name": svc["name"], "journey": svc["journey"], "why": svc["why"],
            "slo": target, "sli": sli, "sli_1h": sli_1h,
            # Budget d'erreur restant : 1 - (erreurs constatées / erreurs tolérées).
            "budget": None if sli is None else 1 - (1 - sli) / allowed,
            # Vitesse de consommation sur 1 h : 1 = on consomme exactement le budget prévu.
            "burn_1h": None if sli_1h is None else (1 - sli_1h) / allowed,
            "downtime_min": round(SLO_DEFS["window_days"] * 1440 * allowed),
            "volume": values.get((sid, "volume")), "volume_unit": svc["volume_unit"],
            "latency": None if not svc.get("latency") else {
                "label": svc["latency"]["label"], "target": svc["latency"]["target"],
                "sli": values.get((sid, "lat")), "sli_1h": values.get((sid, "lat_1h")),
            },
            "extras": [{"label": e["label"], "unit": e["unit"], "value": values.get((sid, f"extra{i}"))}
                       for i, e in enumerate(svc.get("extras") or [])],
        })
    data = {
        "window_days": SLO_DEFS["window_days"], "sla": SLO_DEFS["sla"],
        "sla_downtime_min": round(SLO_DEFS["window_days"] * 1440 * (1 - SLO_DEFS["sla"])),
        "services": services, "error": ", ".join(sorted(errors)) or None,
    }
    _slo_cache[:] = [now, data]
    return data


# --------------------------------------------------------------------------- HTTP

def metrics():
    out = ["# TYPE guichet_lab_replicas gauge"]
    with lock:
        for t in TARGETS:
            s = state[t["id"]]
            labels = f'workload="{t["id"]}",service="{t["group"]}"'
            out.append(f'guichet_lab_replicas{{{labels},state="desired"}} {s["desired"] or 0}')
            out.append(f'guichet_lab_replicas{{{labels},state="ready"}} {s["ready"]}')
        out.append("# TYPE guichet_lab_probe_total counter")
        for (pid, result), n in probe_counts.items():
            out.append(f'guichet_lab_probe_total{{target="{pid}",result="{result}"}} {n}')
        out.append("# TYPE guichet_lab_probe_duration_seconds summary")
        for pid, (total, count) in probe_latency.items():
            out.append(f'guichet_lab_probe_duration_seconds_sum{{target="{pid}"}} {total:.6f}')
            out.append(f'guichet_lab_probe_duration_seconds_count{{target="{pid}"}} {count}')
        out.append("# TYPE guichet_lab_actions_total counter")
        for (tid, action), n in actions.items():
            out.append(f'guichet_lab_actions_total{{workload="{tid}",action="{action}"}} {n}')
        out.append("# TYPE guichet_lab_traffic_rate gauge")
        out.append(f'guichet_lab_traffic_rate {traffic["rate"] if traffic["enabled"] else 0}')
    return "\n".join(out) + "\n"


def snapshot():
    with lock:
        return {
            "targets": [{**t, **state[t["id"]]} for t in TARGETS],
            "probes": [{"id": p["id"], "label": p["label"], "last": probe_last[p["id"]]} for p in PROBES],
            "traffic": dict(traffic),
            "journal": list(journal),
            "grafana_url": GRAFANA_URL,
        }


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def _send(self, code, body, ctype="application/json; charset=utf-8"):
        data = body.encode() if isinstance(body, str) else body
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path == "/metrics":
            self._send(200, metrics(), "text/plain; version=0.0.4")
        elif self.path == "/healthz":
            self._send(200, "ok", "text/plain")
        elif self.path == "/api/state":
            self._send(200, json.dumps(snapshot()))
        elif self.path == "/api/slo":
            self._send(200, json.dumps(slo()))
        elif self.path.startswith("/api/series"):
            query = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
            try:
                minutes = int(query.get("minutes", ["15"])[0])
            except ValueError:
                minutes = 15
            self._send(200, json.dumps(series(minutes)))
        elif self.path in ("/", "/index.html"):
            self._send(200, PAGE, "text/html; charset=utf-8")
        else:
            self._send(404, '{"error":"introuvable"}')

    def do_POST(self):
        # En-tête personnalisé : un autre site ne peut pas l'envoyer sans
        # pré-requête CORS (que l'on n'autorise pas) -> pas de CSRF.
        if self.headers.get("X-Lab") != "1":
            self._send(403, '{"error":"en-tête X-Lab manquant"}')
            return
        try:
            length = int(self.headers.get("Content-Length", "0"))
            body = json.loads(self.rfile.read(length) or b"{}")
            if self.path == "/api/action":
                act(body.get("target"), body.get("action"))
            elif self.path == "/api/traffic":
                with lock:
                    traffic["enabled"] = bool(body.get("enabled", traffic["enabled"]))
                    traffic["rate"] = min(max(float(body.get("rate", traffic["rate"])), 0.2), 20)
            else:
                self._send(404, '{"error":"introuvable"}')
                return
        except ValueError as e:
            self._send(400, json.dumps({"error": str(e)}))
            return
        except urllib.error.HTTPError as e:
            self._send(502, json.dumps({"error": f"API Kubernetes : HTTP {e.code}"}))
            return
        refresh_state()
        self._send(200, json.dumps(snapshot()))


with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "index.html"), encoding="utf-8") as _f:
    PAGE = _f.read()


if __name__ == "__main__":
    threading.Thread(target=state_loop, daemon=True).start()
    for p in PROBES:
        threading.Thread(target=probe_loop, args=(p,), daemon=True).start()
    print(f"Labo de pannes sur :{PORT} ({len(TARGETS)} cibles, {len(PROBES)} sondes)", flush=True)
    ThreadingHTTPServer(("", PORT), Handler).serve_forever()
