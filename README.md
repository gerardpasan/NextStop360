# NextStop360 by GpM1978

App web que avisa con una alarma cuando llegas a tu parada de autobús, metro o tren en Mallorca.

## Archivos

- `index.html`: la app.
- `data.json`: paradas y líneas de EMT Palma y TIB (metro, tren y autobús interurbano).
- `leaflet/`: librería del mapa (Leaflet 1.9.4, licencia BSD). El fondo de calles es de OpenStreetMap.
- `scripts/prep.py`: convierte los datos oficiales (GTFS) en `data.json`.
- `.github/workflows/actualizar-datos.yml`: actualiza `data.json` cada semana de forma automática.

## Publicarla en GitHub Pages

1. Crea un repositorio nuevo en GitHub (por ejemplo, `nextstop360`) y sube todos estos archivos, incluida la carpeta oculta `.github`.
2. Ve a **Settings > Pages**. En **Source** elige **Deploy from a branch**, la rama `main` y la carpeta `/ (root)`. Pulsa **Save**.
3. En unos minutos la app estará en `https://TU-USUARIO.github.io/nextstop360/`. Ábrela en el móvil y acepta el permiso de ubicación.

## Instalarla como app (PWA)

- `manifest.webmanifest`, `sw.js` y los iconos `icon-*.png` permiten instalarla y abrirla sin conexión.
- **Android (Chrome):** botón de compartir de la app > **Instalar NextStop360**, o menú ⋮ > **Instalar app**.
- **iPhone (Safari):** botón **Compartir** > **Añadir a pantalla de inicio**.
- En cada versión nueva, cambia `VERSION` en `index.html` y `CACHE` en `sw.js` para que los móviles descarguen los archivos nuevos.

## Compartir

- **Compartir la app:** envía el enlace de GitHub Pages por WhatsApp o cualquier otra app.
- **Avisar a otros:** antes de activar el aviso, elige a quién avisar desde la agenda (Android con Chrome, también con la app instalada) o a mano (iPhone). Durante el viaje se les envía por WhatsApp el itinerario con un enlace `?seguir=…`, que abre NextStop360 con una vista de seguimiento: paradas que faltan, mapa y llegada prevista, estimadas según el horario. Al llegar, la app prepara el mensaje «Ya he llegado»; quien haya activado «Avisarme cuando llegue» recibe además una notificación automática. Los contactos se guardan solo en tu móvil.
- **Planificador:** trayectos directos y con un transbordo (máximo 300 m a pie entre paradas y 5 min de espera estimada). Los transbordos se proponen si no hay trayecto directo o si son más rápidos.

## Seguimiento en directo y avisos (Supabase)

Va dentro del proyecto **GpMTracker** de Supabase, con tablas y funciones propias que empiezan por `ns360_`. No toca nada de ShopList360 ni de GpM Horas. **Ya está instalado y funcionando:** no hay que hacer nada en Supabase.

- **Viajero:** al activar el aviso con contactos elegidos, la app crea un viaje (`ns360_crear`) y envía su posición cada 20 s (`ns360_actualizar`). Sin GPS, envía la parada en la que debería estar según el horario.
- **Enlace:** `?v=<id>&seguir=<código>`. Con `v`, quien lo abre ve la posición real cada 10 s. Si el servidor no responde, se usa `seguir` para estimar la posición con el horario.
- **«Avisarme cuando llegue»:** la persona que sigue el viaje se suscribe a los avisos push (`ns360_seguir`). Al llegar, la base de datos llama al momento a la función `ns360-push`, que envía la notificación. Una tarea cada 5 min reintenta los avisos pendientes y borra todo lo que tenga más de 24 h.
- **iPhone:** las notificaciones push solo funcionan si NextStop360 está instalada en la pantalla de inicio (iOS 16.4 o posterior).
- **Seguridad:** las tablas no se pueden leer ni escribir directamente. Cada viaje tiene un identificador imposible de adivinar y un secreto que solo conoce el móvil del viajero. Las claves de los avisos se generan y guardan en el servidor.
- **Copia del código del servidor:** `supabase/migrations/` (tablas y funciones) y `supabase/functions/ns360-push/` (envío de avisos). Sirven de referencia o para reinstalarlo; no hace falta subirlos a Supabase otra vez.

## Actualización automática de los datos

- Cada lunes, GitHub descarga los datos de EMT Palma y TIB, regenera `data.json` y lo guarda solo si algo ha cambiado. La app carga siempre la última versión.
- Para actualizar en el momento: pestaña **Actions** > **Actualizar datos de transporte** > **Run workflow**.
- Si en **Settings > Actions > General** los permisos del flujo de trabajo están en solo lectura, cambia a **Read and write permissions** para que pueda guardar el archivo.
- La app muestra abajo, en la pantalla de inicio, la fecha de la última actualización.

## Datos

EMT Palma y TIB / Consorci de Transports de Mallorca, con licencia CC BY 4.0.
