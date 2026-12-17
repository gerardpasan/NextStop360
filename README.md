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
- **Avisar a otros:** antes de activar el aviso, elige a quién avisar (nombre y, si quieres, móvil). Durante el viaje puedes enviarles tu itinerario y, al llegar, la app prepara el mensaje «Ya he llegado». Solo tienes que tocar Enviar en WhatsApp. Los contactos se guardan solo en tu móvil.

## Actualización automática de los datos

- Cada lunes, GitHub descarga los datos de EMT Palma y TIB, regenera `data.json` y lo guarda solo si algo ha cambiado. La app carga siempre la última versión.
- Para actualizar en el momento: pestaña **Actions** > **Actualizar datos de transporte** > **Run workflow**.
- Si en **Settings > Actions > General** los permisos del flujo de trabajo están en solo lectura, cambia a **Read and write permissions** para que pueda guardar el archivo.
- La app muestra abajo, en la pantalla de inicio, la fecha de la última actualización.

## Datos

EMT Palma y TIB / Consorci de Transports de Mallorca, con licencia CC BY 4.0.
