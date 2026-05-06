# Simple Flask web app — the thing we'll be deploying.
# Flask is a tiny Python web framework: perfect for "Hello World" style demos.

from flask import Flask

app = Flask(__name__)


# Root URL ("/") — what users see when they visit the site.
@app.route("/")
def hello():
    return "Hello DevOps!"


# Health check endpoint — used by our monitor script to verify the app is alive.
# Returns plain "ok" + HTTP 200 so any monitoring tool can check it cheaply.
@app.route("/health")
def health():
    return "ok", 200


if __name__ == "__main__":
    # host="0.0.0.0" makes Flask listen on all network interfaces
    # (required so traffic from outside the container can reach it).
    # port=8080 matches the port we'll expose from the container.
    app.run(host="0.0.0.0", port=8080)
