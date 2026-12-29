# NextStop360 by GpM1978

**NextStop360** forma parte de **[Appsis360](https://appsis360.com)**, el catálogo de apps de Gerard Pasan Mora.

Usar la app: [nextstop360.appsis360.com](https://nextstop360.appsis360.com) · Ficha y capturas: [appsis360.com/apps/nextstop360/](https://appsis360.com/apps/nextstop360/) · Manual: [appsis360.com/apps/nextstop360/manual/](https://appsis360.com/apps/nextstop360/manual/)

App web que te dice cómo llegar en autobús, metro, tren o BiciPalma por Mallorca, combinándolos si así llegas antes, y te avisa con una alarma cuando llegas a tu parada.

## Archivos

- `index.html`: la app.
- `data.json`: paradas y líneas de EMT Palma y TIB (metro, tren y autobús interurbano).
- `leaflet.js` y `leaflet.css`: librería del mapa (Leaflet 1.9.4, licencia BSD, ver `LICENSE-leaflet.txt`). El fondo de calles es de OpenStreetMap.
- `prep.py`: convierte los datos oficiales (GTFS) en `data.json`.
- `.github/workflows/actualizar-datos.yml`: actualiza `data.json` cada semana de forma automática.

## Publicarla en GitHub Pages

**Importante:** todos los archivos de la app van en la raíz del repositorio, junto a `index.html`. La única carpeta obligatoria es `.github/workflows/`, donde va `actualizar-datos.yml`. Sin ella, la actualización automática de los datos no funciona. La carpeta `supabase/` es solo una copia de referencia y puede ir en cualquier sitio.

Para crear el archivo de la actualización automática desde la web de GitHub: **Add file → Create new file**, escribe como nombre `.github/workflows/actualizar-datos.yml` (al escribir las barras, GitHub crea las carpetas), pega el contenido del archivo y pulsa **Commit changes**.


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
- **Enlace corto:** `…/NextStop360/?v=Ab3xK9p2` (código de 8 caracteres). Quien lo abre ve la posición real cada 10 s, un enlace para abrirla en Google Maps y el chat. Si no hay servidor, la app usa `?seguir=<código largo>`, que estima la posición con el horario.
- **Viajes compartidos contigo:** cada viaje que abres se guarda en tu móvil durante 24 h. En la pantalla de inicio aparecen todos con su estado y un mapa con todos a la vez.
- **Chat:** quien viaja y quien le sigue pueden escribirse, con mensajes rápidos («¿Ya has llegado?», «Voy con retraso»…) o texto libre. Si han activado los avisos, a cada uno le llega una notificación con el mensaje del otro.
- **Tiempo en la portada:** la app consulta Open-Meteo (api.open-meteo.com, sin clave) cada 30 minutos con una posición redondeada a 0,1° (unos 10 km): la del GPS si ya la tiene o, si no, el centro de Palma. También usa la hora de salida y puesta del sol para dibujar el día, el atardecer o la noche.
- **Buscar direcciones:** el destino admite cualquier dirección o lugar de Mallorca. Mientras escribes, la app consulta Photon (photon.komoot.io); si no hay resultados y pulsas Intro, Nominatim (nominatim.openstreetmap.org). Solo se envía el texto escrito, nunca la ubicación, y los resultados se limitan a Mallorca. Datos © colaboradores de OpenStreetMap.
- **Bici (BiciPalma):** el planificador propone ir en BiciPalma hasta la parada (o desde la parada hasta el destino) cuando ahorra al menos 3 minutos, y hacer todo el trayecto en bici si es como mucho 5 minutos más lento que la mejor opción. Solo usa estaciones con bicis libres (al salir) y anclajes libres (al llegar), consultados en directo en CityBikes (`api.citybik.es`). El tiempo en bici es una estimación: distancia en línea recta × 1,3, a 16 km/h por carril bici y 12 km/h el resto, más 2 minutos para coger y dejar la bici. Los carriles bici salen de OpenStreetMap (© colaboradores de OpenStreetMap, ODbL) y se guardan en `bici.json` con `prep_bici.py`, que se ejecuta en la actualización semanal. Se puede desactivar con el interruptor «Incluir BiciPalma en las rutas», arriba del planificador.
- **Bus a demanda (TAD) de la EMT:** las 7 líneas TAD (TaD1, TaD2, TaD7, TaD8, TaD28, TaD29 y TaD31B) están en la lista «Bus a demanda de la EMT» de la pantalla de inicio y aparecen al buscar sus zonas (Son Gual, Puntiró, Torre de n'Hug, Son Llinàs…). Muestran si hoy hay servicio, el horario, que hay que reservar y la parada donde enlazan con la red, para planificar hasta allí. La EMT no publica sus paradas, así que no hay aviso de parada en el tramo TAD. Los horarios están en la constante `TAD` de index.html; si cambian, se editan ahí.
- **Con la pantalla apagada:** una web no puede seguir usando el GPS ni hacer sonar una alarma con el móvil bloqueado. Por eso, al activar un aviso, la app programa en el servidor dos notificaciones de respaldo según el horario: «Prepárate para bajar» y «¡Bájate ya!». Llegan aunque el móvil esté bloqueado. A los padres, si el móvil deja de enviar la posición, se les muestra dónde debería ir según el horario y se les avisa si no ha llegado 5 minutos después de la hora prevista.
- **Viaje en curso e historial:** el viaje activo se guarda en el móvil. Si cierras o recargas la app, aparece «Tienes un viaje en curso» para volver a él. Tus viajes de los últimos 30 días quedan en «Tus viajes recientes» (solo en tu móvil).
- **«Avisarme al llegar y de sus mensajes»:** la persona que sigue el viaje se suscribe a los avisos push (`ns360_seguir_c`). Al llegar, la base de datos llama al momento a la función `ns360-push`, que envía la notificación. Una tarea cada 5 min reintenta los avisos pendientes y borra todo lo que tenga más de 24 h.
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

## Historial de versiones

- **v1.7.1 (29/12/2026)**: corregidas las líneas circulares (misma parada al principio y al final): los viajes compartidos ya no se quedan en «Cargando…» y la alarma avisa en la parada correcta.
- **v1.7.0 (27/12/2026):** próximos pasos según el horario oficial. `prep.py` guarda en cada sentido las salidas («x», contadas en la primera parada) y en «cal» los días en que circula cada servicio durante 60 días (calendar, calendar_dates y frequencies). El planificador suma la espera al tiempo total, ordena por llegada y oculta las líneas que no pasan en 3 horas si hay alternativas. Enlaces al tiempo real oficial (app EMT Palma, TIB Próximas salidas, SFM) con el número de parada.
- **v1.6.4 (27/12/2026):** `atras360.js` corregido: al entrar por un enlace compartido, el botón atrás cierra la ventana abierta.
- **v1.6.3 (27/12/2026):** interruptor «Mostrar rutas con 2 transbordos» (desmarcado por defecto, se recuerda). Con él, el planificador busca también rutas de tres líneas (origen → intermedia → destino, transbordos de hasta 300 m) y las muestra si no hay otra opción o si ahorran tiempo.
- **v1.6.2 (27/12/2026):** sin combinación andando, taxi o coche hasta la parada más práctica (solo en el extremo que lo necesita, como mucho un tercio del camino o 4 km), taxi o coche desde la última parada si el destino queda lejos, y taxi o coche para todo el trayecto como alternativa. Tiempo estimado por tramos de velocidad.
- **v1.6.1 (27/12/2026):** recordatorios de temporada activados por defecto, en una línea pequeña al final del inicio para desmarcarlos (solo llegan con los avisos permitidos); se quita la oferta en «Has llegado». Restaurado `sw.js`, que v1.6.0 subió vacío (sin él no había avisos push ni uso sin conexión).
- **v1.6.0 (27/12/2026):** «Volver a casa»: la casa se guarda solo en el dispositivo (`ns360.casa`) con «🏠 Guardar como mi casa» en la pantalla del destino, y aparece la primera en Guardados. De 14:00 a 2:00, si el permiso de ubicación ya está concedido y estás a más de 800 m, el inicio muestra la tarjeta con la mejor opción. No pide permisos nuevos ni envía la ubicación.
- **v1.5.0 (27/12/2026):** «Recordatorios de temporada» en el inicio, apagados por defecto, y oferta única en «Has llegado». 12 avisos al año (Sant Sebastià, Día de la Tierra, bici, playa, Semana de la Movilidad, Navidad) a las 11:00, separados 6 días y nunca a quien ha usado la app en 3 días. El móvil solo se guarda mientras están encendidos (`ns360_temp_subs`); textos y fechas en `ns360_temporada`.
- **v1.4.1 (27/12/2026):** se retira «Letra grande»; pie más corto.
- **v1.4.0 (27/12/2026):** el botón atrás cierra ventanas y avisa antes de salir (`atras360.js`); «Letra grande» en el pie (`colores360.js`).
- **v1.3.9 (26/12/2026):** saludo por momentos del día (madrugada, mañana, tarde, noche) y dibujo de la portada con el cielo (sol, atardecer, luna) y el tiempo actual de Open-Meteo (nubes, lluvia, tormenta, niebla, nieve y temperatura).
- **v1.3.8 (26/12/2026):** la cabecera de cada opción salta de línea en vez de solaparse; el saludo de la portada ya no usa el nombre de compartir.
- **v1.3.7 (26/12/2026):** pantalla de inicio nueva: saludo según la hora, «¿Dónde vamos hoy?» con una frase que cambia, buscador arriba y tarjeta «¿Ya estás dentro?» para marcar solo la parada.
- **v1.3.6 (26/12/2026):** búsqueda de cualquier dirección de Mallorca en el destino (Photon mientras escribes y Nominatim al pulsar Intro, ambos de OpenStreetMap).
- **v1.3.5 (25/12/2026):** enlace «Privacidad» en el pie con el compromiso de privacidad y lo que guarda la app (`privacidad360.js`).
- **v1.3.4 (24/12/2026):** aviso común de las apps 360 al entrar tras una actualización, con «Ver novedades» (`novedades.json`), y aviso de versión nueva sin recargar.
- **v1.3.3 (24/12/2026):** aviso de versión nueva al abrir la app después de una actualización; manual con instalar, bus a demanda, pantalla apagada y actualizaciones.
- **v1.3.2 (24/12/2026):** textos de invitación, recorrido y manual con la bici; el mensaje del viaje avisa si el último tramo es en BiciPalma; pie con fecha, Recorrido e Instalar.
- **v1.3.1 (21/12/2026):** interruptor «Incluir BiciPalma en las rutas» arriba del planificador.
- **v1.3.0 (21/12/2026):** BiciPalma en el planificador (bici + bus/metro y todo en bici) con bicis libres en directo y tiempo estimado según los carriles bici.
- **v1.2.1 (19/12/2026):** ayuda para abrir en la app instalada los viajes que te comparten.
- **v1.2.0 (18/12/2026):** bus a demanda (TAD) de la EMT.
- **v1.1.1 (18/12/2026):** mensaje para compartir la app con para qué sirve y cómo instalarla.
- **v1.1.0 (18/12/2026):** avisos de respaldo con la pantalla bloqueada y aviso a la familia si hay retraso.
- **v1.0.0 (18/12/2026):** recorrido de bienvenida y guía para instalar.
- **v0.9.0 (18/12/2026):** enlace corto, viajes compartidos contigo, chat, historial y viaje en curso.
- **v0.8.0 (17/12/2026):** seguimiento en directo y avisos push.
