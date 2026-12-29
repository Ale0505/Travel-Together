# Travel Together · GitHub Pages + Supabase

Aplicación web en español para planificar viajes entre dos personas. No contiene viajes de ejemplo. Conserva el diseño y animaciones de la versión anterior, con campos de texto adaptados a iPhone (16 px, sin desactivar el zoom manual).

## 1. Crear el proyecto de Supabase

Crea un proyecto nuevo exclusivo para Travel Together (no uses el proyecto de ABYSS). Guarda su contraseña de base de datos en privado. No hace falta ninguna clave secreta en GitHub.

En el panel de Supabase:
1. Ve a **SQL Editor → New query**.
2. Abre el archivo `supabase/migrations/20261228000000_travel_together.sql` y copia todo su contenido.
3. Pulsa **Run**. Hazlo una vez en el proyecto nuevo. Crea las tablas, las funciones RPC y los permisos privados por usuario/viaje, y habilita Realtime para los viajes.

## 2. Activar cuentas por correo

En **Authentication → Providers**, habilita Email. Recomendamos mantener la confirmación de correo activada. La recepción de correos de registro y recuperación depende de la configuración de envío de tu proyecto; para más uso configura un SMTP propio.

En **Authentication → URL Configuration**:
- **Site URL**: la dirección pública de GitHub Pages de Travel Together, por ejemplo `https://TU-USUARIO.github.io/TU-REPOSITORIO/` (cámbiala por la real).
- En **Redirect URLs**, añade la misma dirección exacta. Si se usa otra ruta del repositorio (por ejemplo `index.html`) añade esa URL también; para permitir el retorno a la página con el código de invitación, puedes añadir una regla limitada a ese repositorio como `https://TU-USUARIO.github.io/TU-REPOSITORIO/**`. No uses un comodín global.

## 3. Activar enlaces cortos de Booking

En **Edge Functions**, crea una función llamada exactamente `booking-resolve` y pega el contenido de `supabase/functions/booking-resolve/index.ts`. Despliega la función. Alternativamente puedes desplegarla usando la CLI de Supabase, desde la raíz de este proyecto:

```bash
supabase functions deploy booking-resolve --project-ref TU_PROJECT_REF
```

La configuración incluida mantiene `verify_jwt = true`. La aplicación envía el token de sesión al resolver el enlace cuando estás conectado; entra a tu cuenta para usar esta función. Comprueba en tu proyecto que las solicitudes autenticadas funcionan.

Esta función solo sigue redirecciones públicas HTTPS de Booking.com para convertir un enlace `Share-…` en la URL completa de un alojamiento. La app extrae el nombre orientativo y las fechas/ocupación si figuran en la URL. No obtiene fotos, precios en directo, valoraciones, servicios ni disponibilidad de Booking: esos campos se introducen a mano. Si Booking no entrega una redirección válida, abre el enlace y copia la URL completa. La función no utiliza la API comercial de Booking.

## 4. Conectar el frontend y publicar en GitHub Pages

En el panel de Supabase, copia la **Project URL** (de forma `https://xxxx.supabase.co`) y la **Publishable key** (empieza por `sb_publishable_`) o la antigua clave pública **anon**.

**Esta versión ya incluye la URL y la clave pública de tu proyecto Travel Together en `config.js`.** No necesitas editarlo. Si cambias de proyecto, edita `config.js` con los datos públicos del nuevo proyecto:

```js
window.TRAVEL_TOGETHER_CONFIG = {
  projectURL: 'https://TU-PROYECTO.supabase.co',
  key: 'TU-CLAVE-PUBLICA'
};
```

Nunca uses una clave secret, service_role ni la contraseña de la base de datos. Una clave publishable o anon es pública por diseño; las políticas de acceso y funciones del backend protegen los datos.

Sube al repositorio todos los archivos del ZIP conservando sus rutas. En GitHub Settings → Pages, publica desde la rama principal y raíz del repositorio (o tu configuración existente). No necesitas ejecutar Node para publicar esta app. El frontend usa la biblioteca Supabase JS por CDN. Abre la URL HTTPS publicada.

Si aún no configuras el archivo, la app seguirá funcionando en local. También puedes probar la conexión manualmente mediante **Perfil → Supabase · Cuentas y Booking → Conectar**, pero para que el enlace de invitación funcione en el móvil de otra persona sin configurar nada, publica `config.js` con los datos públicos correctos.

## 5. Uso compartido

1. Crea y confirma tu cuenta, o inicia sesión.
2. Crea un viaje.
3. Desde el viaje, pulsa la opción para invitar y copia el enlace.
4. La otra persona abre el enlace en su móvil, crea su propia cuenta o inicia sesión, y se incorpora al viaje. El enlace caduca a los siete días y solo admite una incorporación por invitación. Cada viaje admite dos participantes.
5. Cada uno puede editar el viaje y votar desde su propia cuenta. Los cambios se guardan en la nube y se sincronizan entre dispositivos. El propietario puede eliminar el viaje; su compañero puede abandonarlo.

Los viajes de modo local permanecen separados de los viajes de cuenta. Para subir los que ya hayas creado, usa **Perfil → Importar viajes locales**. Se copian sin sustituir otros viajes de la cuenta. Los votos simulados del compañero no se importan. Los comentarios importados conservan su contenido, pero pasan a identificarse con la cuenta que los importa.

Los cambios en distintos campos se combinan usando revisiones de documento. En una edición simultánea del mismo campo se conserva la última edición aplicada; la eliminación de un elemento prevalece frente a su edición. Se usa Realtime y una consulta periódica como respaldo. Las imágenes subidas se guardan comprimidas dentro del viaje; cada documento de viaje tiene un límite de 8 MiB. Todavía no se utiliza Supabase Storage.

## 6. Funciones existentes

- Inspiración, fotos de Openverse/Wikimedia, imágenes propias y enlaces. El buscador guarda los créditos de fuente/licencia.
- Notas de los sitios: motivo, horarios y detalles útiles.
- Travel Match, mapa, transportes, alojamientos y comparación de opciones, itinerario, presupuesto, comentarios y actividad.
- Los alojamientos «Por valorar» no se suman al presupuesto hasta marcarlos «Seleccionado» o «Reservado».
- Modo local disponible sin cuenta, con datos guardados en el navegador. Los servicios externos necesitan conexión.

## 7. Comprobaciones y alcance

Se ha ejecutado la migración en PostgreSQL local (PGlite) con roles y usuarios simulados, comprobando creación, invitación, acceso privado, revisión de documento, protección de votos y eliminación/abandono. Se han comprobado también las operaciones principales del frontend con un backend simulado.

Pendiente después de crear el proyecto: desplegar la migración y la función, confirmar el envío real de emails, probar el enlace entre dos cuentas reales y verificar en iPhone. No se incluye ninguna credencial ni se ha conectado un proyecto real.


## Actualización visual · Monograma TT

Esta revisión incorpora el logo elegido en la cabecera, el menú lateral, el acceso a la cuenta y los iconos de navegador e instalación. No modifica la base de datos, permisos, configuración de cuentas ni Booking.

**Para actualizar la web existente, sube `index.html`, `manifest.webmanifest` y los cuatro archivos PNG que empiezan por `tt-` a la raíz del mismo repositorio GitHub.** Todos van junto a `index.html`, sin crear carpetas nuevas. `config.js` ya está configurado y no ha cambiado. No ejecutes otra vez la migración SQL ni cambies las claves por esta actualización. 

En iPhone: abre la web publicada en Safari, pulsa Compartir → Añadir a pantalla de inicio. Si ya tenías el acceso anterior, puedes quitar solo ese icono y volver a añadir la web (no borres los datos de Safari). El icono está preparado para iOS y las plataformas que admitan el manifiesto web. No se ha añadido un service worker ni funcionamiento completo sin conexión.

## Actualización del mapa interactivo

El mapa usa Leaflet 1.9.4 con teselas de OpenStreetMap y búsqueda por nombre mediante el geocodificador público Photon (Komoot). Necesita internet, no requiere claves nuevas. Los servicios públicos son adecuados para uso personal de bajo volumen; su disponibilidad no está garantizada. Las solicitudes se limitan y cachean localmente; no se envían notas ni datos de cuenta a los servicios cartográficos.

- El destino aparece por nombre, incluso cuando aún no hay coordenadas guardadas.
- Busca lugares, añade un resultado o marca un punto directamente en el mapa.
- Selecciona un emoji, categoría, o escribe uno propio al añadir o editar un lugar.
- Los lugares antiguos sin coordenadas se buscan de forma progresiva (hasta ocho por visita al mapa). Las coincidencias sugeridas se distinguen y se pueden confirmar para guardar sus coordenadas compartidas. Las coincidencias pueden ser ambiguas; comprueba el sitio antes de confirmarlo.
- Puedes mover un marcador desde su ficha y guardar las nuevas coordenadas.
- Los emojis y las coordenadas confirmadas se conservan dentro del documento de viaje existente, sincronizado por Supabase; no se necesita ninguna migración SQL.
- Se conserva el logo TT de la versión anterior. Sube `index.html`, `config.js`, `manifest.webmanifest` y los cuatro PNG `tt-*.png` a la raíz del repositorio. No hay que cambiar la base de datos ni Brevo.

## Actualización del menú móvil · TT Bounce

El icono de la sección activa flota por encima de la barra y salta hacia la siguiente sección con un rebote suave. Conserva las secciones Mis viajes, Planificar, Actividad y Perfil, así como el botón de añadir. La animación solo se reproduce al cambiar de sección y respeta la opción de accesibilidad «Reducir movimiento». No modifica los datos, el mapa, el logo ni la conexión Supabase. Si ya subiste la actualización del mapa y el logo, solo tienes que sustituir `index.html`. Si no, sube todos los archivos de la raíz del ZIP (incluidos los PNG y el manifiesto). No es necesario volver a ejecutar SQL.
