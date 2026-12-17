# MPGC.TV para Apple TV

La app se instala con el identificador `tv.mpgc.app`. Origin conserva sus datos. En el primer inicio puedes explorar las portadas y la televisión en abierto. Elige **Perfil → Vincular Stremio** y sigue las instrucciones en tu dispositivo para acceder a tu cuenta. Atrás vuelve a Inicio desde la pantalla de vinculación. La compilación sin claves no habilita el acceso a cuentas de Nuvio.

## Uso con el mando

- Inicio, Películas, Series y Anime comparten la barra superior y el diseño de las filas. Al entrar en una plataforma, su logo, su buscador y sus filtros sustituyen a las pestañas principales. Las carátulas conservan el mismo comportamiento. El dock deja 56 puntos entre iconos. Inicio muestra también las filas que caben bajo la primera, con carátulas de 240 × 360 puntos. El selector de plataformas incluye los [cinco logotipos locales](../packaging/tvos/Providers/README.md). En modo invitado aparece **Vincular Stremio** junto al icono de perfil.
- Para abrir **Perfiles y ajustes**, sube a la barra, desplázate a la izquierda de la lupa y pulsa el avatar. Con una cuenta de Stremio puedes añadir perfiles locales. La lista y el progreso del perfil principal se sincronizan con Stremio. Los perfiles adicionales guardan sus datos en este Apple TV y comparten los complementos.
- Con la presentación cinematográfica, las carátulas contiguas intercambian espacio al mover el foco. El título, el degradado y la imagen se mueven juntos. Al detenerte, si el título tiene una vista previa disponible y la tienes activada, el sonido sube progresivamente hasta el volumen que hayas elegido en los ajustes de reproducción. El volumen cero mantiene el silencio.
- El botón central abre el elemento. La pulsación larga conserva las acciones de Origin. El botón Atrás cierra el panel o recupera el nivel anterior. En las vistas nativas la sensibilidad depende del motor de foco de tvOS. El ajuste de gestos del motor antiguo solo afecta a la entrada que aún pasa por SDL.
- La lupa usa el buscador de tvOS. El teclado aparece junto a los resultados y acepta el [teclado de un iPhone cercano](https://support.apple.com/es-es/guide/tv/atvb827791d6/tvos). Desde Películas o Series la lupa preselecciona el formato de la pestaña. En una plataforma se busca dentro del formato y género seleccionados. En la guía se buscan programas y canales. Al cerrar el buscador se conserva la selección del menú.
- Cada plataforma organiza hasta doce filas por formato. La primera contiene todos los títulos recibidos según el orden elegido. Las demás agrupan novedades, valoraciones, recomendaciones y géneros. El cálculo local combina posición, puntuación y afinidad con los géneros de los títulos de **Seguir viendo** que aparecen en la selección. Los títulos en curso se excluyen de la fila de recomendaciones.
- En una plataforma, filtra por formato y género, cambia el orden o busca en los títulos recibidos. **Todo** borra los filtros. Pulsa Atrás para volver al selector. Las filas de los complementos y **Seguir viendo** están integradas en Inicio.
- En **TV en directo**, cambia el destacado con izquierda o derecha y pulsa el botón central para verlo. El destacado rota cada nueve segundos salvo con Reducir movimiento o VoiceOver. Si falta la imagen del programa, se muestra la identidad del canal. La guía actualiza la programación cada minuto mientras está abierta. También puedes buscar por canal o por programa y consultar los siguientes horarios. **Fútbol** y **Deportes** organizan hasta 72 horas de emisiones por disciplina y separan los resúmenes identificables. Busca por equipo cuando figure en la tarjeta. Elige un programa futuro para consultar su descripción o abrir el canal antes del inicio. «En antena» indica lo que emite el canal, incluidas las repeticiones. La identificación depende de los títulos y las descripciones del canal. **Mis canales** abre las fuentes de TV de los complementos compatibles cuando existen.
- Los listados de [Cinemeta](https://v3-cinemeta.strem.io/manifest.json) y del [complemento de plataformas](https://7a82163c306e-stremio-netflix-catalog-addon.baby-beamup.club/manifest.json) contienen metadatos de terceros. La primera página de cada tipo puede omitir títulos, incluir otros países o mostrar títulos en inglés. La disponibilidad de reproducción depende de las fuentes configuradas.
- **Partidos** muestra los horarios de [LaLiga](https://www.laliga.com/iframes/external-consumer-broadcast) y los encuentros de Champions publicados por UEFA en los próximos 45 días. La hora se presenta en la zona del Apple TV. El canal de LaLiga procede de la ficha oficial. Para Champions se indica el operador de España, sin determinar la señal específica. La consulta se activa al entrar y se renueva cada diez minutos mientras la sección sigue abierta. Si falta una de las agendas se consulta la agenda pública de Sport HD como respaldo para esa competición. Sus horarios se marcan sin confirmar. No se envían credenciales de Stremio. Abrir la agenda no activa P2P. En la compilación personal con [Outpace](../tools/apple/outpace/README.md) y fuentes configuradas, pulsar la ficha desde cinco minutos antes del inicio hasta 135 minutos después busca automáticamente una señal. Se comprueban fecha y hora peninsular, equipos y número de canal con Fútbol en la TV. Los canales pueden cambiar su programación y el intervalo es una estimación. No hay reconocimiento del contenido del vídeo. Si falta la asignación del canal, no se elige un partido al azar. Las conexiones P2P exponen la IP a otros participantes.
- [TDTChannels](https://www.tdtchannels.com/) aporta la lista pública de canales y la guía XMLTV. Al elegir una emisión se comprueban hasta cuatro manifiestos HTTPS del canal y se entrega al reproductor el que anuncia el mayor ancho de banda. El servidor puede imponer restricciones y una respuesta válida no garantiza la reproducción completa. Usa solo fuentes autorizadas. El uso de P2P puede exponer tu dirección IP a otros participantes.

## Arquitectura de la interfaz

[Navigation.swift](../src/platform/tvos/Navigation.swift) presenta la barra principal y la de cada plataforma con botones de SwiftUI. Al subir a la barra, el foco entra por la pestaña activa. Al abrir una ficha se mantiene la sección de procedencia. SwiftUI anima las entradas y salidas de las páginas y conserva la anterior durante la transición, sin permitir que reciba pulsaciones. Con Reducir movimiento se usa un fundido breve.

El dock de la 4.8 recupera el comportamiento de la 4.6. Cada logo vuelve a ser una imagen de UIKit que tvOS puede elevar e inclinar con el dedo sobre el mando. La 4.7 le añadía un recorte y un contorno de cinco puntos. Al cambiar las vistas de los filtros hay que mantenerlos separados de los logos.

[Browse.swift](../src/platform/tvos/Browse.swift) presenta los filtros de Mi lista, los títulos de fila, el progreso de Seguir viendo, avisos de carga y estados vacíos. También compone las fotos, la hora y los títulos del salvapantallas. [Guide.swift](../src/platform/tvos/Guide.swift) compone los destacados y las emisiones de TV en directo. [MPGCTV.m](../src/platform/tvos/MPGCTV.m) conserva la imagen de cada programa entre fotogramas y actualiza la información horaria cada minuto.

[Preferences.swift](../src/platform/tvos/Preferences.swift) utiliza List, Section, Toggle y Button. Elige una categoría, pulsa el botón central para entrar y usa Atrás para recuperar la selección. La columna izquierda muestra la explicación de la opción o una vista previa. El foco vertical lo gestiona tvOS. El modelo recibe la identidad de la fila enfocada y conserva los valores, las acciones y la ordenación de Origin.

[Sheets.swift](../src/platform/tvos/Sheets.swift) contiene los diálogos de confirmación, las acciones de una carátula y los menús de perfiles y plataformas. Cancelar recibe el foco inicial en las confirmaciones. [Account.swift](../src/platform/tvos/Account.swift) presenta los perfiles, el teclado del PIN y los campos de acceso en reposo y las instrucciones de vinculación. La vista del QR recibe una máscara de imagen generada localmente. [Help.swift](../src/platform/tvos/Help.swift) muestra el contenido de la guía y el estado de los diagnósticos.

[Media.swift](../src/platform/tvos/Media.swift) compone las fichas, el reparto, las acciones, las temporadas, las tarjetas de episodios y las filas de fuentes. [Reviews.swift](../src/platform/tvos/Reviews.swift) presenta las puntuaciones y comentarios. [Options.swift](../src/platform/tvos/Options.swift) muestra los encabezados, pistas y opciones dentro de los paneles de [NativeOptions.inc](../src/platform/tvos/NativeOptions.inc). [ViewKinds.h](../src/platform/tvos/ViewKinds.h) define las vistas y valida el número de campos compartidos entre C y Swift.

[NativeScene.m](../src/platform/tvos/NativeScene.m) utiliza UIKit para las superficies de foco, la pulsación larga, el efecto de las carátulas y la composición con el vídeo. [MPGCSearch.m](../src/platform/tvos/MPGCSearch.m) usa UISearchController para el teclado y el dictado. [SearchResults.swift](../src/platform/tvos/SearchResults.swift) muestra los resultados en una cuadrícula de SwiftUI que conserva la identidad de cada título al llegar nuevas respuestas. Los modelos compartidos de Origin aún gobiernan la navegación lógica, parte de la geometría, los atajos y las animaciones. La pantalla de arranque, algunas previsualizaciones, ilustraciones de ayuda, estados de edición y elementos auxiliares siguen pasando por el dibujo compartido. Hay rutas de compatibilidad para otros sistemas e idiomas de derecha a izquierda.

## Pantalla de inicio de tvOS

Coloca MPGC.TV en la primera fila del Apple TV y deja el foco sobre el icono. Sube con el mando para entrar en [Top Shelf](https://developer.apple.com/design/human-interface-guidelines/top-shelf). La extensión puede mostrar hasta doce carátulas horizontales con el progreso de **Seguir viendo**. Si la lista está vacía muestra **Destacados**. Seleccionar abre la ficha. Reproducir intenta iniciar directamente el título o episodio identificado.

Puedes desactivarlo en **Ajustes → Reproducción → Seguir viendo en la pantalla de inicio**. Ten en cuenta que las carátulas pueden verse en la pantalla de inicio compartida. Los perfiles protegidos con PIN se ocultan. La extensión lee del llavero local los títulos, imágenes, avances e identificadores opacos. La app comprueba cada acción contra la lista del perfil activo antes de abrirla. Los enlaces de reproducción y las credenciales se quedan en la aplicación.

## Reproducción

- Desde la compilación 4.12, la ficha de una película busca enlaces en los [canales de Balandro y Alfa adaptados a tvOS](TV-Sources.md). Las cifras junto a Reproducir indican archivos distintos encontrados. La comprobación de pares y pistas de audio empieza al reproducir. Puedes desactivar cada proveedor en **Ajustes → Reproducción**.

- La compilación 4.9 activa una vez la selección automática por idioma y calidad. Para cambiar el idioma usa **Ajustes → Preferencias → Idioma de audio**. **Reproducir** y **Reanudar** vuelven a comparar las fuentes. Mantén pulsado el botón de reproducción de la ficha para elegir a mano. **Solo fuentes reproducibles** omite WatchHub y TMDB Streaming en la consulta de enlaces y descarta accesos externos. Los complementos siguen instalados.
- En español, la app da prioridad al castellano explícito. Una bandera es una pista menos fiable. Una lista larga de banderas puede indicar subtítulos. Con prioridad de idioma, la selección automática P2P exige alguna indicación del audio solicitado o alternativo cuando conoce el código. Las etiquetas «Dual» y «Multi» por sí solas no bastan. Una fuente mal etiquetada podría quedar fuera. La selección manual sigue disponible.
- En la ficha, junto a **Reproducir**, el altavoz abre **Idioma de audio**. La elección se guarda localmente por perfil y por película o serie. Las opciones son usar los ajustes generales, español con preferencia por el castellano e inglés. Al elegir inglés se usa también en la selección automática, al reanudar y en el reproductor. Los episodios con identificador de IMDb comparten la preferencia de su serie.
- Desde la compilación 4.11, en la selección automática por idioma, si gana una fuente P2P se pueden comprobar hasta cuatro torrents distintos a la vez. La app repone los descartados con los siguientes de la lista. No hay un máximo fijo de tres intentos. El tiempo total está limitado a 45 segundos y Atrás cancela la búsqueda. Si no quedan opciones, la app avisa antes de ese límite.
- Cada comprobación pide al motor la lista de archivos y una lectura de hasta 128 KiB del comienzo del vídeo mediante el servidor local del motor. El tráfico entre pares puede ser mayor por el tamaño de las piezas y la lectura anticipada. Si la cabecera Matroska contiene las pistas de audio, se da prioridad al idioma comprobado. El nombre, la calidad, la compatibilidad y las etiquetas sirven para ordenar las demás opciones. La búsqueda concede hasta dos segundos adicionales a los candidatos en curso tras la primera respuesta útil. Se cierra el resto y el reproductor utiliza el mismo torrent que ya respondió. Los enlaces directos mantienen su flujo normal de apertura.
- AVKit espera a que se pueda mostrar un fotograma antes de presentar los controles del sistema. Con el reproductor avanzado la app abre el vídeo P2P silenciado y examina las pistas de audio cuando están disponibles. Si todas las pistas identifican otros idiomas, la app descarta esa opción y durante media hora evita copias con el mismo nombre de archivo o de edición y el mismo tamaño declarado para ese episodio e idioma. Si faltan los datos de las pistas, depende de las etiquetas del complemento. La disponibilidad de pares puede cambiar durante el visionado.
- Durante cinco minutos se ignoran los enlaces fallidos, incluidos los que solo cambian la lista de rastreadores del mismo archivo P2P. Estos registros se conservan en memoria mientras se ejecuta la app. Cada comprobación P2P puede conectar con pares aunque el archivo termine descartado.
- En **Ajustes → Reproducción → Reproductor de Apple** puedes elegir si usar AVKit en las películas y episodios con enlaces MP4, M4V, MOV y HLS compatibles. [ApplePlayback.swift](../src/platform/tvos/ApplePlayback.swift) mantiene el reloj de Origin sincronizado con AVPlayer. Las pistas integradas y la barra de tiempo las controla tvOS. El menú **MPGC.TV** abre el selector de fuentes, los subtítulos externos o el reproductor avanzado. El cambio conserva el enlace resuelto y solicita una búsqueda precisa a la posición actual.
- Si AVKit falla, si pasan 15 segundos sin imagen o si el formato no se reconoce por la extensión, la app utiliza libmpv. El motor P2P sigue resolviendo los enlaces antes de elegir reproductor. La opción de la guía para los directos HLS es independiente.
- Con el reproductor avanzado, sube desde los botones hasta la barra y desliza horizontalmente para mover el cursor. [Timeline.swift](../src/platform/tvos/Timeline.swift) muestra el tiempo, el búfer y los segmentos. La búsqueda se envía al soltar. Los saltos por pulsaciones siguen usando la duración configurada. La transferencia de fotogramas usa videotoolbox-copy para evitar que la salida de 10 bits se convierta en una imagen azul en OpenGL ES.

## Pruebas en Apple TV

Usa un perfil de prueba para evitar que las pruebas de reproducción modifiquen el historial personal.

1. En Inicio, comprueba los cinco logos. Con el dedo apoyado en el mando inclina un logo sin pulsar. Comprueba que se eleva sin borde blanco y sin tapar a los vecinos. Sube a la barra, comprueba que recibe el foco Inicio, baja y entra en Disney+. Cambia el formato, baja a una fila y vuelve a Inicio. Abre Películas y baja a una fila. Pasa de una carátula a otra y comprueba que la ficha horizontal y el tráiler corresponden al mismo título.
2. En una serie, elige una temporada y un episodio. Abre las fuentes y vuelve atrás. Verifica que el mando regresa al episodio correcto.
3. Recorre Anime, Mi lista, Buscar y Ajustes. Busca el mismo título en la lupa y dentro de una plataforma. Comprueba los resultados al escribir, abre una ficha y vuelve con Atrás. Verifica que el mando recupera el foco al cerrar el teclado.
4. Reproduce un archivo propio. Prueba pausa, avance, retroceso, audio y el panel de subtítulos. Comprueba también un directo, el cambio de reproductor y el regreso a la guía.
5. Con una aplicación firmada que incluya el motor P2P, ejecuta `bash tests/mpgc/release.sh /ruta/a/Origin.app` para comprobar los componentes del paquete.

## Compilación personal en macOS

Se necesita Xcode con el SDK de tvOS, Python 3, CMake, Ninja y las [dependencias de Origin](building.md). El objetivo es tvOS 17 o posterior en Apple Silicon. Los PNG se incluyen en el repositorio y se pueden regenerar con `swift packaging/tvos/Icon.swift`.

```sh
bash tools/apple/build-deps.sh tvos
bash tools/engine/tvos/build.sh
bash tests/mpgc/run.sh
bash tests/swipe/mpgc.sh
KEYS=/dev/null bash packaging/tvos/pack.sh
```

El segundo paso genera `build/libsbengine.dylib` para el dispositivo. Si falta, el paquete se genera sin P2P. Para instalar en un Apple TV propio hay que volver a firmar las bibliotecas y la app con un certificado de desarrollo y un perfil que incluya el dispositivo y coincida con el identificador. Guarda perfiles, claves, listas personales y paquetes firmados fuera del repositorio.

Para la extensión Top Shelf con perfil de desarrollo comodín, coloca primero el perfil en `Origin.app/embedded.mobileprovision`. Antes de firmar la aplicación, ejecuta `python3 packaging/tvos/TopShelf/sign.py /ruta/a/Origin.app /ruta/a/permisos.plist "$IDENTITY"`. El script ajusta el grupo de llavero en la copia de los permisos y firma la extensión. Firma el contenedor con esos permisos actualizados. Verifica el resultado con `bash tests/mpgc/release.sh /ruta/a/Origin.app`.

## Integrar cambios de Origin

Si el clon solo tiene el remoto origin, añade el original una vez con `git remote add upstream https://github.com/betterstremio/origin.git`. Comprueba los cambios antes de fusionar.

```sh
git switch tvos/native
git fetch upstream --tags
git log --oneline HEAD..upstream/main
git diff HEAD...upstream/main -- tools/build-engine.sh tools/engine src/platform/tvos
git merge upstream/main
MPGC_ROOT="$PWD" bash tools/engine/tvos/fetch.sh --pins
```

La receta para tvOS lee las revisiones de nuvio-engine y libtorrent que fija Origin. Si cambian, comprueba los parches, la revisión de try_signal y las versiones de Boost y OpenSSL. Recompila el motor y la aplicación, pasa las pruebas y verifica la navegación y reproducción en el dispositivo antes de ejecutar `git push origin tvos/native`. La actualización es manual. Los lanzamientos del repositorio original no incluyen esta interfaz.
