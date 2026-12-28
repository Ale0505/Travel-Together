# Travel Together — prototipo 1

Aplicación web independiente y responsive para planificar viajes entre dos personas. No contiene viajes ni datos de ejemplo. Crea un viaje desde la pantalla inicial.

## Abrir

Abre `index.html` en un navegador moderno. El prototipo no necesita instalación ni compilación. Para publicarlo en GitHub Pages, sube `index.html` al repositorio, habilita Pages desde la rama principal y abre la URL publicada. Las funciones principales no dependen de servicios externos.

## Actualización: selector de fotografías

En los formularios de viajes y de ideas, pulsa **Buscar fotos**. Introduce el destino o lugar, selecciona una fotografía y guarda. La búsqueda usa Openverse (fotografías con licencia abierta) y Wikimedia Commons como respaldo, sin claves de API. Guarda la URL de la miniatura y los créditos del autor, fuente y licencia; revisa la licencia original si vas a reutilizar las fotos fuera de tu planificación personal. El buscador y las fotos remotas necesitan internet. Puedes igualmente subir una imagen propia o pegar su URL. No se incluyen viajes de ejemplo.

## Actualización: notas de los lugares y comodidad en iPhone

En Inspiración, cada idea admite tres campos opcionales: motivo (por qué nos gusta), horario/mejor momento y detalles útiles (reservas, precios, recomendaciones, etc.). Se muestran en la ficha, al votar en Travel Match y los horarios también en el listado del mapa. Las notas guardadas en versiones anteriores se conservan como motivo. Los campos de texto, selectores y áreas de notas utilizan 16 px como mínimo en iOS/móviles para evitar el zoom automático de Safari al escribir, sin desactivar el zoom manual.

## Actualización: resolver enlaces cortos de Booking

La versión incluye una Edge Function de Supabase que convierte un enlace público `booking.com/Share-…` en la URL completa del alojamiento. Solo sigue redirecciones HTTPS de Booking.com, sin cargar la página del hotel ni consultar la API oficial. Conserva los parámetros de fechas y ocupación cuando están presentes y elimina el seguimiento. Los enlaces completos siguen funcionando sin configurar Supabase.

### Activación (una vez)

1. Crea o elige un proyecto de Supabase dedicado a Travel Together.
2. En Edge Functions, crea/deploya una función llamada `booking-resolve`. Usa el código de `supabase/functions/booking-resolve/index.ts`. También puedes desplegarla con la CLI desde este proyecto: `supabase functions deploy booking-resolve --project-ref TU_PROJECT_REF`. La configuración incluida mantiene `verify_jwt = true`.
3. En Project Settings → API Keys, copia la URL del proyecto y la clave **publishable** (o la antigua clave **anon**). No copies nunca la clave secreta ni service_role.
4. Abre Travel Together → Perfil/Configuración → Conexión de Booking. Introduce la URL y la clave pública. Guarda.
5. En alojamiento, pega el enlace Share y pulsa Importar datos del enlace.

La aplicación guarda esta configuración por separado de las copias de seguridad de viajes. La función recibe exclusivamente enlaces de Booking y no accede a ninguna tabla ni sesión de usuario. Para este prototipo, la clave pública no identifica a una persona; la función no maneja datos privados. Cuando se implementen cuentas, se añadirá autenticación de usuario, límites de uso robustos y control de acceso antes de publicar para terceros. No se importan precios, fotos, valoraciones, disponibilidad o servicios sin la futura conexión oficial de Booking. Si Booking bloquea o no devuelve una redirección, se ofrece abrir el enlace y copiar la URL completa.

## Actualización: alojamientos y Booking.com

Pega una URL HTTPS válida de Booking.com y pulsa **Importar datos del enlace**. El prototipo extrae únicamente los datos presentes en la propia URL: nombre orientativo del slug, fechas de entrada y salida, adultos y habitaciones. Los enlaces cortos de Booking se resuelven a través de la Edge Function cuando está configurada; sin ella, no contienen estos datos en la URL. Elimina algunos parámetros de seguimiento/sesión conocidos antes de guardar el enlace. El nombre orientativo se puede corregir.

La ficha permite buscar o subir una fotografía, editar ubicación, precio total en euros, valoración de 0 a 10, tipo de habitación, servicios/notas y estado. El diseño ofrece una comparación de precio total, precio por noche, valoración, votos y estado. Cada perfil local puede elegir un favorito; cuando coinciden, se señala Travel Match. El módulo Travel Match también enlaza a las votaciones de alojamientos.

**Presupuesto:** las opciones con estado «Por valorar» no se suman hasta que se marquen «Seleccionado» o «Reservado». Los alojamientos creados con versiones anteriores se consideran seleccionados, para mantener el cálculo previo.

No se consultan datos reales de inventario, fotografías, valoraciones ni precios de Booking en esta versión. Los datos no incluidos en la URL son manuales. En una fase posterior, una función de Supabase con autenticación podrá recibir una URL sanitizada, resolver el alojamiento con la API autorizada de Booking y devolver nombre, ubicación, imágenes y valoración; los endpoints de disponibilidad/precio se consultarán por fechas y ocupación. Mantener el token y X-Affiliate-Id exclusivamente como secretos del backend, no en GitHub. No hay credenciales en este código.

## Disponible en esta versión

- Crear, modificar y eliminar viajes; foto de portada y fechas opcionales.
- Inspiración con búsqueda integrada de imágenes, fotos propias, enlaces, notas y categorías.
- Travel Match con voto independiente de los dos perfiles simulados en el mismo dispositivo.
- Mapa: enlaces de Google Maps y visualización inicial de coordenadas vía OpenStreetMap si hay conexión a internet.
- Transporte, alojamiento con comparador y Travel Match, itinerario y presupuesto (solo se suman los alojamientos seleccionados o reservados).
- Comentarios, registro de actividad, modo oscuro, configuración y exportación/importación JSON.
- Animaciones de interfaz y navegación adaptada a móvil/ordenador.

## Próxima fase

Conectar Supabase Auth, tablas de viajes y participantes, invitaciones seguras, base de datos con RLS, Storage para portadas e imágenes, suscripciones Realtime, notificaciones y recuperación de metadatos de enlaces. Esta versión guarda el estado local bajo `travel-together-v1` y **no** sincroniza ni envía invitaciones reales. El perfil compañero solo simula la colaboración en local. El asistente IA queda deliberadamente fuera de esta versión. Los mapas externos requieren conexión y las fotos URL dependen de su servidor. Para facilitar las pruebas, el perfil inicial puede editarse desde Configuración.

El archivo está autocontenido (HTML, CSS y JavaScript), sin dependencias de compilación. No contiene credenciales ni claves.
