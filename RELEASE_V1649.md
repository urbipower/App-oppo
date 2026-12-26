# OPPO Academy MX V16.49 — candidata de rendimiento, seguridad y UX

Esta rama no modifica los datos de producción. No aplicar la migración ni desplegar las funciones hasta aprobar pruebas de integración con cuentas de ensayo.

## Rendimiento
- El HTML inicial baja de unos 5,2 MB a 163 KB; el JS diferido y versionado ocupa unos 1,22 MB. Los 39 WebP originales se sirven por separado, bajo demanda, y conservan su contenido.
- Consulta de perfil con dos peticiones y columnas explícitas, manteniendo el merge de XP, cursos, racha y Ollie. Consejo del día por cuenta/fecha con caché y deduplicación.
- Bandeja de retos: 8 s al estar en bandeja; 24 s fuera de ella, pausa en segundo plano/sin red y backoff de errores. Las rondas online activas conservan 1,2 s en primer plano. No se cambian temporizadores de juego ni reglas de puntuación.
- Índices nuevos y política RLS equivalente en `supabase/release/v1649.sql`. SQL exclusivamente aditivo salvo ajustes de configuración de funciones/política, sin cambios de registros.

## Seguridad
- Verificación de sesión en el servidor para ambos servicios de IA; validación método, origen, tipo y límite de cuerpo; errores genéricos; timeout del proveedor; limitador compartido 24/min/cuenta validada, sólo servicio de backend. La IA en línea requiere sesión; Ollie local y contenido local siguen disponibles al invitado.
- No se añaden secretos al cliente. El archivo SQL mantiene RLS; fija search_path de dos funciones trigger. Se limpia sólo el campo local heredado `password` si existe, sin tocar progreso.
- CORS predeterminado: https://urbipower.github.io. Si se usa otro dominio legítimo, configurar `ACADEMY_ALLOWED_ORIGINS` server-side antes de desplegar.
- CSP limitada compatible con los scripts existentes (object-src, base-uri, form-action) y política de referer. No sustituye una CSP estricta de cabeceras; la política de scripts y dependencias queda para una fase de migración validada.

## Diseño (15 principios)
- Tesler / carga cognitiva / Pareto: accesos útiles y consejo diario antes de enlaces secundarios, menos texto repetido.
- Proximidad / similitud / región común / conexión uniforme: tarjetas, controles y áreas de configuración coherentes.
- Divulgación progresiva / reconocer antes de recordar: ajustes en desplegable, navegación identificable, cinco pestañas.
- Estética / posición serial: controles activos perceptibles, nombres breves, jerarquía y espacio táctil.
- Valor por defecto / usuario activo: carrusel manual, disponibilidad por demanda y navegación con el mismo flujo; consejo inmediato.
- Pico y final / Parkinson: se conservan resultados con imágenes, acciones de continuación y límites de tiempo existentes; no se cambia la evaluación por motivos estéticos.

## Menú inferior Liquid Glass
- Barra flotante con superficie translúcida, reflejo suave y selección deslizante verde; modo oscuro y alternativa sin desenfoque. Cinco botones de ancho uniforme con etiquetas visibles e iconos consistentes, incluyendo el Ollie de siempre en el centro.
- No altera la lógica de navegación, el progreso, las cuentas ni los permisos. Respeta áreas seguras y preferencia de movimiento reducido.

## Pruebas
- `node --check academy-v1649.js`
- `node tests/test-nav.cjs`: cinco accesos, selección ARIA en ambos sentidos, preservación de subtabs y comprobaciones estructurales. Prueba visual y de toque en 320–500 px añadida al test de navegador (pendiente de Chromium).
- `node tests/test-logic.cjs` desde raíz: conservación de progreso, consultas, caché, polling y capturas en 6 mapas.
- `node tests/test-edge.cjs` desde raíz: ambos endpoints, sesión ausente/inválida, CORS, tamaño, formato, rate limit y éxito con proveedor simulado.
- Las 39 imágenes pasaron verificación WebP y el HTML no tiene IDs duplicados.
- `node tests/test-browser.cjs` desde raíz: necesita Playwright y Chromium instalados. **Pendiente de ejecución:** el binario de Chromium del entorno no estaba disponible. Se sirven respuestas falsas en las pruebas: nunca usar cuentas de promotores reales.
- Pendiente: ensayo de login/recuperación y registro reales con cuentas de ensayo, sesión de dos usuarios en Arena, permisos por rol, reportes, integración IA y carga en entorno aislado (300 y luego 3000 usuarios modelados, no contra producción). Validar SQL con copia de prueba, no ejecutar directamente en producción antes de estas pruebas.

## CI permanente
- `.github/workflows/academy-checks.yml` ejecuta las pruebas en ramas `stability-*` y solicitudes a main, solo cuando el repositorio es público. Ejecutores estándar, sin artefactos, cachés, secretos, credenciales de producción ni despliegues.
- Chromium con estilos reales y red externa bloqueada, salvo los archivos estáticos previamente descargados por CI; el servidor de datos se simula. PostgreSQL 17 desechable verifica únicamente los objetos afectados por la migración (fixtures ficticios, idempotencia, progreso, RLS y rate limit, 3,000 identidades sintéticas; no equivale a 3,000 conexiones simultáneas).
- No es una integración completa con el esquema/auth/Edge Functions de producción. La publicación sigue condicionada a las pruebas de integración, disponibilidad de backup y revisión del despliegue.

## Orden de despliegue una vez aprobado
1. Verificar backup recuperable, dominio permitido y rama base sin cambios incompatibles.
2. Aplicar SQL de forma transaccional; verificar índices, permisos de rate_limit y RLS, sin cambiar perfiles ni calificaciones.
3. Desplegar funciones IA después del SQL. Probar login, Ollie y Cliente IA con cuentas de ensayo; la clave del proveedor sigue en Secrets.
4. Publicar frontend y comprobar assets, acceso, navegación y resultados. Mantener posibilidad de revertir frontend y versiones anteriores de Edge Functions.
