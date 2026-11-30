# Portal de trazabilidad

Flask registra lotes en PostgreSQL y autentica con Keycloak (cliente confidencial `portal-trazabilidad`). El endpoint `GET /salud` comprueba el acceso a la tabla de lotes y responde 200 sin iniciar sesión.

## Variables de entorno

| Variable | Valor |
|---|---|
| `OIDC_ISSUER` | URL del realm de Keycloak |
| `OIDC_CLIENT_ID` | `portal-trazabilidad` |
| `OIDC_CLIENT_SECRET` | Secreto del cliente OIDC |
| `DATABASE_URL` | URL PostgreSQL que usa el portal |
| `SECRET_KEY` | Clave para firmar las cookies del portal |
| `POSTGRES_PASSWORD` | Contraseña de PostgreSQL usada por Compose, igual a la que figura codificada en `DATABASE_URL` |

## Prueba local

Exporta las variables en tu sesión o usa `--env-file` con un archivo privado fuera de Git. Para el Compose local usa la dirección `postgres:5432`, usuario `portal` y base `trazabilidad` en `DATABASE_URL`. Keycloak permite el callback de laboratorio `http://localhost:8000/oidc/callback`. El navegador y el contenedor deben poder alcanzar el issuer.

```sh
docker compose -f compose.yml -f compose.local.yml up --build -d --wait
curl --fail http://localhost:8000/salud
docker compose -f compose.yml -f compose.local.yml down
```

En Azure, `70-portal.yml` combina `compose.yml` con `compose.nube.yml`. Caddy expone HTTPS en 443 para el FQDN de `portal_url` y administra el certificado. PostgreSQL y el puerto 8000 de Flask se quedan en la red de Compose. La cuenta de calidad consulta las tres plantas, el rol de planta permite capturar en su propia planta y TI puede operar en todas.
