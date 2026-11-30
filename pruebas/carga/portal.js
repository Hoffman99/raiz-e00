import http from 'k6/http';
import { check, sleep } from 'k6';

const portal = __ENV.PORTAL_URL.replace(/\/$/, '');
const niveles = [1, 5, 10, 20, 40];
const segundos = Number(__ENV.DURACION_NIVEL || 20);
if (!Number.isInteger(segundos) || segundos < 3 || segundos > 120) {
  throw new Error('DURACION_NIVEL debe estar entre 3 y 120 segundos');
}

const escenarios = {};
const umbrales = {};
for (const [indice, usuarios] of niveles.entries()) {
  const nombre = `vu_${usuarios}`;
  escenarios[nombre] = {
    executor: 'constant-vus',
    vus: usuarios,
    startTime: `${indice * (segundos + 2)}s`,
    duration: `${segundos}s`,
    gracefulStop: '2s',
  };
  umbrales[`http_req_duration{scenario:${nombre}}`] = ['p(95)<1000'];
  umbrales[`http_req_failed{scenario:${nombre}}`] = ['rate<0.01'];
}

export const options = {
  scenarios: escenarios,
  thresholds: umbrales,
  summaryTrendStats: ['avg', 'med', 'p(95)'],
};

export default function () {
  const respuesta = http.get(`${portal}/salud`, {
    timeout: '2s',
    responseCallback: http.expectedStatuses(200),
  });
  check(respuesta, { 'salud devuelve HTTP 200': (r) => r.status === 200 });
  sleep(1);
}
