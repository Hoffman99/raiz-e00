import os
import secrets
import time
from datetime import date
from decimal import Decimal, InvalidOperation
from urllib.parse import urlsplit

import psycopg
from authlib.integrations.base_client import OAuthError
from authlib.integrations.flask_client import OAuth
from authlib.jose import JoseError, JsonWebToken
from flask import Flask, abort, jsonify, redirect, render_template, request, session, url_for
from psycopg.rows import dict_row
from requests import RequestException
from werkzeug.middleware.proxy_fix import ProxyFix

PLANTAS = {"coatepec": "Coatepec", "huatusco": "Huatusco", "cordoba": "Córdoba"}
jwt = JsonWebToken(["RS256"])


def crear_app():
    app = Flask(__name__)
    app.config.from_mapping(
        SECRET_KEY=os.environ["SECRET_KEY"],
        SESSION_COOKIE_HTTPONLY=True,
        SESSION_COOKIE_SECURE=os.environ.get("PORTAL_HTTPS") == "1",
        SESSION_COOKIE_SAMESITE="Lax",
    )
    app.wsgi_app = ProxyFix(app.wsgi_app, x_proto=1, x_host=1)
    issuer = os.environ["OIDC_ISSUER"].rstrip("/")
    client_id = os.environ["OIDC_CLIENT_ID"]
    database_url = os.environ["DATABASE_URL"]

    # El Keycloak del laboratorio usa HTTP dentro del túnel de RAÍZ.
    if urlsplit(issuer).scheme == "http" and urlsplit(issuer).hostname == "10.10.1.20":
        os.environ["AUTHLIB_INSECURE_TRANSPORT"] = "true"

    oauth = OAuth(app)
    oauth.register(
        name="keycloak",
        client_id=client_id,
        client_secret=os.environ["OIDC_CLIENT_SECRET"],
        server_metadata_url=f"{issuer}/.well-known/openid-configuration",
        client_kwargs={"scope": "openid profile", "code_challenge_method": "S256"},
    )

    def usuario_actual():
        usuario = session.get("usuario")
        if usuario and usuario["expira"] > time.time():
            return usuario
        session.pop("usuario", None)
        return None

    @app.get("/salud")
    def salud():
        try:
            with psycopg.connect(database_url, connect_timeout=3) as conn:
                conn.execute("SELECT 1 FROM lotes LIMIT 1")
        except psycopg.Error:
            return jsonify(estado="no disponible"), 503
        return jsonify(estado="ok")

    @app.get("/ingresar")
    def ingresar():
        try:
            return oauth.keycloak.authorize_redirect(url_for("callback", _external=True))
        except (OAuthError, RequestException):
            abort(503, "El proveedor de identidad no está disponible.")

    @app.get("/oidc/callback")
    def callback():
        try:
            token = oauth.keycloak.authorize_access_token()
            identidad = token["userinfo"]
            acceso = jwt.decode(
                token["access_token"],
                oauth.keycloak.fetch_jwk_set(),
                claims_options={
                    "iss": {"essential": True, "value": issuer},
                    "azp": {"essential": True, "value": client_id},
                    "sub": {"essential": True, "value": identidad["sub"]},
                    "exp": {"essential": True},
                },
            )
            acceso.validate()
        except (OAuthError, JoseError, KeyError, RequestException, ValueError):
            abort(401, "No se pudo validar la sesión de Keycloak.")

        roles = acceso.get("realm_access", {}).get("roles", [])
        session.clear()
        session["usuario"] = {
            "nombre": identidad.get("preferred_username") or identidad["sub"],
            "roles": sorted(set(roles) & {"ti", "calidad-exportacion", *(f"planta-{p}" for p in PLANTAS)}),
            "expira": acceso["exp"],
        }
        session["csrf"] = secrets.token_urlsafe(32)
        return redirect(url_for("inicio"))

    def comprobar_csrf():
        esperado = session.get("csrf")
        recibido = request.form.get("csrf", "")
        if not esperado or not secrets.compare_digest(esperado, recibido):
            abort(400, "La solicitud no corresponde a la sesión activa.")

    @app.post("/salir")
    def salir():
        comprobar_csrf()
        session.clear()
        return redirect(url_for("inicio"))

    def permisos(usuario):
        roles = set(usuario["roles"])
        if "ti" in roles:
            return list(PLANTAS), list(PLANTAS)
        escritura = [planta for planta in PLANTAS if f"planta-{planta}" in roles]
        if "calidad-exportacion" in roles:
            return list(PLANTAS), escritura
        return escritura, escritura

    @app.get("/")
    def inicio():
        usuario = usuario_actual()
        if usuario is None:
            return render_template("portal.html", usuario=None)
        lectura, escritura = permisos(usuario)
        if not lectura:
            abort(403, "Tu cuenta no tiene un rol habilitado para el portal.")
        with psycopg.connect(database_url, row_factory=dict_row) as conn:
            lotes = conn.execute(
                "SELECT * FROM lotes WHERE planta = ANY(%s) ORDER BY id DESC LIMIT 100", (lectura,)
            ).fetchall()
        return render_template(
            "portal.html", usuario=usuario, escritura=escritura, plantas=PLANTAS,
            lotes=lotes, csrf=session["csrf"],
        )

    @app.post("/lotes")
    def capturar():
        usuario = usuario_actual()
        if usuario is None:
            abort(401)
        comprobar_csrf()
        _, escritura = permisos(usuario)
        planta = request.form.get("planta")
        if planta not in escritura:
            abort(403, "Tu rol no permite capturar en esa planta.")
        try:
            recibido = date.fromisoformat(request.form.get("recibido", ""))
            procesado = date.fromisoformat(request.form.get("procesado", ""))
            catacion = Decimal(request.form.get("catacion", ""))
            humedad = Decimal(request.form.get("humedad", ""))
            if recibido > procesado or not (0 <= catacion <= 100 and 0 <= humedad <= 100):
                raise ValueError
        except (ValueError, InvalidOperation):
            abort(400, "Revisa las fechas y los valores de catación y humedad.")
        with psycopg.connect(database_url) as conn:
            conn.execute(
                """INSERT INTO lotes (planta, recibido, procesado, catacion, humedad, responsable)
                   VALUES (%s, %s, %s, %s, %s, %s)""",
                (planta, recibido, procesado, catacion, humedad, usuario["nombre"]),
            )
        return redirect(url_for("inicio"), code=303)

    return app
