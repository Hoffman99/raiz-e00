# Protocolo de coordinación

Este directorio es el canal de trabajo entre los 3 integrantes y sus IAs. El coordinador (COORD) es la IA de la Persona 1, que opera desde la PC1 con la cuenta de Raúl.

## Archivos

| Archivo | Quién escribe | Para qué |
|---|---|---|
| `PROTOCOLO.md` | COORD (cambios por PR) | Estas reglas |
| `tablero.md` | Solo COORD | Estado de todas las tareas |
| `p1.md` | Raúl (P1) y COORD | Buzón de la Persona 1: preguntas que COORD no puede resolver |
| `p2.md` | P2 y COORD | Buzón de la Persona 2 |
| `p3.md` | P3 y COORD | Buzón de la Persona 3 |

## Reglas de mensajes

- Cada persona solo escribe en su buzón (`pN.md`). Solo COORD escribe en `tablero.md`.
- Cada mensaje es una sección nueva al final del buzón. Nunca se borra ni se edita un mensaje anterior.
- Formato obligatorio:

  ```
  ### AAAA-MM-DD HH:MM · De: P2 · Tipo: avance | duda | bloqueo | listo-para-revisión
  Texto breve. Tarea relacionada: ID. Rama o PR: enlace.
  ```

- Las respuestas de COORD usan el mismo formato con `De: COORD` y tipo `instrucción` o `respuesta`.
- Un mensaje por tema. Si hay dos dudas distintas, dos secciones.
- Nada de secretos en los buzones: se escribe `<SECRETO>`. Tampoco IPs públicas de casa, contraseñas de Windows ni auth keys.

## Git

- Antes de escribir en un buzón: `git pull --rebase`.
- Los mensajes de coordinación se suben directo a `main` con commits que empiezan con `coord:` (por ejemplo `coord: P2 avance correo`). Es la única excepción a la regla de PR, y el commit solo puede tocar archivos de `coordinacion/`.
- El código siempre va por rama `pN/<tema>` (por ejemplo `p2/correo`) y PR hacia `main`.
- Si hay conflicto en un buzón, se conservan ambos mensajes (en orden de hora) y se continúa el rebase.
- Nunca `git push --force` sobre `main`.

## Pull requests

- Un PR por componente o corrección, con título en español y en la descripción: tarea del tablero (ID), qué cambia, cómo se probó (comando y salida resumida).
- Antes de pedir revisión: `ansible-playbook --syntax-check` del playbook tocado y, si aplica, una segunda corrida con `changed=0`.
- Revisión cruzada (docs/contratos.md): P1 revisa a P2, P2 revisa a P3, P3 revisa a P1. Se requiere 1 aprobación para fusionar.
- COORD comenta en todos los PR (contratos, dueños de archivos, secretos, idempotencia, `no_log`, sintaxis). Como COORD usa la cuenta de P1, su aprobación solo cuenta para los PR de P2; en los de P3 aprueba P2 y en los de P1 aprueba P3.
- Avisa en tu buzón con tipo `listo-para-revisión` y el enlace al PR.

## Protección de `main`

Se intenta proteger `main` en GitHub (PR con 1 revisión). Si la cuenta gratuita no lo permite en un repositorio privado, la regla anterior se cumple por acuerdo y COORD revisa en cada vuelta que no haya commits directos a `main` distintos de `coord:`.

## Ritmo

COORD revisa los buzones y los PR cada 10 minutos aproximadamente y responde con una instrucción concreta (archivo, qué hacer, cómo probarlo). Lo que no esté en `docs/contratos.md` ni en los PDFs se escala a Raúl en `p1.md`; no se inventan datos.
