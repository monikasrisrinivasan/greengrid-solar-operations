import logging
import os
import time
import uuid
from flask import Flask, jsonify, render_template, request, g
from prometheus_client import Counter, Histogram, generate_latest, CONTENT_TYPE_LATEST
from app.data import FACILITIES

REQUESTS = Counter("greengrid_http_requests_total", "HTTP requests", ["method", "endpoint", "status"])
LATENCY = Histogram("greengrid_http_request_duration_seconds", "Request duration", ["endpoint"])

def create_app():
    app = Flask(__name__)
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
    app.config["VERSION"] = os.getenv("APP_VERSION", "1.0.0")
    app.config["FAIL_MODE"] = os.getenv("FAIL_MODE", "false").lower() == "true"

    @app.before_request
    def before():
        g.started = time.monotonic()
        g.request_id = request.headers.get("X-Request-ID", str(uuid.uuid4()))[:64]

    @app.after_request
    def after(response):
        endpoint = request.url_rule.rule if request.url_rule else "unknown"
        REQUESTS.labels(request.method, endpoint, str(response.status_code)).inc()
        LATENCY.labels(endpoint).observe(time.monotonic() - g.started)
        response.headers["X-Request-ID"] = g.request_id
        app.logger.info("request_id=%s method=%s path=%s status=%s", g.request_id, request.method, request.path, response.status_code)
        return response

    @app.get("/")
    def index():
        return render_template("index.html", facilities=FACILITIES, total=sum(f["generation_kw"] for f in FACILITIES), offline=sum(f["status"] == "Offline" for f in FACILITIES), version=app.config["VERSION"])

    @app.get("/api/facilities")
    def facilities():
        return jsonify(FACILITIES)

    @app.get("/api/summary")
    def summary():
        return jsonify({"total_facilities": len(FACILITIES), "total_generation_kw": sum(f["generation_kw"] for f in FACILITIES), "facilities_offline": sum(f["status"] == "Offline" for f in FACILITIES)})

    @app.get("/health")
    def health():
        if app.config["FAIL_MODE"]:
            app.logger.error("Controlled failure enabled request_id=%s", g.request_id)
            return jsonify({"status": "unhealthy", "version": app.config["VERSION"]}), 503
        return jsonify({"status": "healthy", "version": app.config["VERSION"]})

    @app.get("/metrics")
    def metrics():
        return generate_latest(), 200, {"Content-Type": CONTENT_TYPE_LATEST}

    return app

app = create_app()
if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
