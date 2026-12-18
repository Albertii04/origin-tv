# MPGC.TV en Xcode

Abre `MPGC.xcodeproj`. Elige el equipo de desarrollo local en Signing & Capabilities para el destino de iPhone. Los identificadores son independientes y la firma de Apple no se guarda en Git.

| Esquema | Resultado |
| --- | --- |
| MPGC-iPhone | Aplicación SwiftUI para iPhone físico con iOS 17 o posterior. Xcode firma e instala con Run. |
| MPGC-AppleTV | Destino de compilación externa para tvOS. Build utiliza el empaquetador de tvOS. La firma de la app y de su extensión Top Shelf sigue siendo un paso independiente. |

El grupo Compartido enlaza directamente los archivos de ambas compilaciones. Por compatibilidad con el empaquetador están en src/platform/tvos. ChannelArt.swift contiene el diseño de las tarjetas. MPGCData.m procesa listas, horarios, orden y secciones por plataforma. Source*.swift contiene la búsqueda de fuentes. Los dos motores proceden de las mismas recetas y se compilan para cada SDK. Para cambiar un motor, vuelve a generar los binarios de ambas plataformas. Una modificación de Swift u Objective-C se recoge al compilar cada destino. Hay que volver a instalar cada producto.

Las pantallas de iPhone viven en src/platform/iphone. Los gestos táctiles, el reproductor y el ciclo de vida son específicos de iOS. Los controles del mando y Top Shelf son específicos de tvOS.

## Dependencias locales

Con Xcode completo, las herramientas de construcción de Apple del proyecto, CMake, Ninja, Rust y rust-src instalados, ejecuta desde la raíz del repositorio lo siguiente en un Mac.

```sh
bash packaging/iphone/prepare.sh
bash tools/engine/tvos/build.sh
bash tests/mpgc/run.sh
bash tests/mpgc/phone.sh
```

La primera orden reutiliza las dependencias de build/apple si ya existen. El archivo local build/apple/tv/MatchSources.plist es un array de URL de listas compartido entre los dos productos. Se crea vacío en una instalación nueva. Ni las listas personales ni las credenciales se publican. El segundo comando reconstruye libsbengine para tvOS. Para reconstruir la variante de iPhone usa packaging/iphone/engine.sh y copia build/libsbengine-ios.dylib a build/apple/phone/libsbengine.dylib. Para reconstruir Ace Stream usa tools/apple/outpace/build.sh con MPGC_APPLE_PLATFORM igual a ios o tvos y MPGC_OUTPACE_DIR apuntando a la ruta absoluta de build/apple/phone o build/apple/tv, respectivamente.

## iPhone 4.28

Inicio ofrece las cinco plataformas con búsqueda automática al escribir, filtros y ordenación mediante el catálogo compartido con tvOS. El menú superior permite cambiar de plataforma. Las fichas buscan fuentes al entrar y al cambiar de idioma o episodio. Ajustes permite desactivar la elección automática. La búsqueda P2P comprueba hasta cuatro candidatos en paralelo y continúa con otros si fallan. El motor con subida limitada exige un valor positivo. En iPhone se usan 256 KiB/s.

AVKit proporciona los controles y las pistas nativas en formatos compatibles. El reproductor alternativo usa mpv y controles de SwiftUI. Los tráilers disponibles se abren en YouTube. Al terminar un episodio se puede avanzar al siguiente si existe. Directo comparte datos de competiciones y coincidencias de emisión con tvOS. Mantén pulsado un canal para elegir señal. Las emisiones dependen de las listas disponibles.

Hay hasta seis perfiles locales. La escritura de lista y progreso en Stremio es opcional, solo para el perfil principal, y se activa en Ajustes al iniciar sesión. No hay equivalencia completa con los ajustes avanzados de tvOS ni con sus previsualizaciones al enfocar una carátula.

Regenera los tres PNG desde la raíz con `swift packaging/tvos/Icon.swift --iphone`. Ejecuta `bash tests/mpgc/phone.sh --online` para comprobar los modelos y consultar los catálogos y `bash tests/mpgc/run.sh` para las pruebas compartidas. Estas pruebas no comprueban reproducción en un dispositivo real.

## Controles de reproducción y dock en 4.29

AVKit usa `requiresLinearPlayback` para los canales en iOS y tvOS. El tipo de contenido determina el modo de reproducción incluso si el servidor anuncia una duración. En el reproductor alternativo se desactiva la barra de mpv, se mantienen los controles de posición para películas y episodios y se indica «EN DIRECTO» para los canales. En tvOS la posición del reproductor alternativo se indica en números.

Ambos productos dibujan las tarjetas de Inicio con `src/platform/tvos/PlatformArt.h` y los PNG y JPG de `packaging/tvos/Providers`. Para comparar los dos paquetes, pasa la ruta de la app de iPhone como segundo argumento de `tests/mpgc/release.sh`.

## Menú global y reproducción bajo demanda en 4.30

El menú principal de tvOS agrupa las pestañas en un único destino de foco y procesa una selección adyacente por contacto o pulsación. Los menús de plataforma y VoiceOver conservan los botones independientes. Las pruebas de secuencias de entrada se ejecutan con `bash tests/mpgc/navigation.sh`.

Para películas y series en iPhone se conserva AVKit como primera opción en formatos compatibles. Cuando hace falta mpv, el dispositivo intenta el mismo motor gráfico OpenGL que en Apple TV, con una superficie GLKit independiente y sin bloquear el hilo principal hasta el instante de presentación. GLKit y OpenGL ES están obsoletos en iOS. Se conserva la salida de software si falla la inicialización de la GPU. La televisión en directo mantiene su ruta anterior.

Para comparar el trabajo del hilo principal, se usó un MKV local H.264 1080p a 30 fps sin audio con un patrón testsrc2. En la app de pruebas se midió desde la entrada en drawFrame hasta la entrega de la imagen al sistema. La medición incluye las esperas, no mide el tiempo completo de GPU ni la red. Con la salida previa fueron 7349,8 ms para 253 entregas y en la nueva 761,3 ms para 249. El contador de descartes de mpv fue cero en ambos casos.

## Arranque y espera de datos en 4.31

El arranque reproduce una animación local sin audio con AVPlayerLayer. El nombre se estira hasta revelar el icono. Se puede regenerar con `python3 packaging/apple/intro.py` en macOS. Con Reducir movimiento se muestra el símbolo mediante un fundido. La animación solo aparece al iniciar el proceso. Los catálogos se cargan por debajo.

Para películas y series con mpv en iPhone se solicitan hasta 20 segundos de lectura anticipada con el límite de memoria anterior de 48 MiB. Si la reproducción P2P deja de avanzar durante dos segundos y el reproductor informa de espera de datos, el aviso muestra la velocidad y los pares del motor. Son estadísticas agregadas del motor. Un par conectado puede no entregar la siguiente pieza necesaria. En las pruebas de desarrollo con el mismo clip y un único par local, al retrasar piezas intermedias se agotó el búfer a los 2,73 segundos sin pérdidas de fotogramas notificadas.

## Selección y búfer de películas y series (4.32)

El adaptador de iPhone en `Selector.c` compila el selector de tvOS de `core/best.c`. Ambos usan la misma cola de cuatro comprobaciones, el mismo análisis de audio y los mismos criterios de desempate. El iPhone entrega la lista reunida en la ficha y usa la prioridad de idioma predeterminada de MPGC.TV. El Apple TV admite preferencias locales y puede empezar a evaluar mientras aún llegan fuentes. La elección se calcula en cada dispositivo y no se sincroniza. Las pruebas deterministas de `tests/mpgc/run.sh` no requieren pares reales.

La reserva predeterminada para vídeo bajo demanda es de hasta 300 segundos. La descarga comienza en paralelo a la reproducción. El tamaño en memoria, el bitrate y la velocidad de los pares limitan la duración real. En iPhone, mpv dedica al búfer de lectura como máximo la octava parte de la memoria física o 512 MiB, lo que sea menor. Tras agotar la reserva, mpv intenta recuperar cuatro segundos antes de continuar. AVPlayer gestiona su propia recuperación. Los directos mantienen su configuración anterior.

## Prioridad de castellano (4.33)

En automático con prioridad de idioma español se busca una pista identificada como castellano o una edición anunciada explícitamente en castellano. Una etiqueta genérica `spa` no permite confirmar la región. En un MKV, un audio identificado como exclusivamente latino invalida el anuncio de castellano. Las URL directas y las cabeceras incompletas dependen de la descripción del proveedor. La selección manual sigue disponible.

Las comprobaciones mantienen una alternativa reproducible mientras terminan las de mayor prioridad, hasta diez segundos por candidato y con margen para iniciar el reproductor dentro del plazo global. Se prueban cuatro a la vez. No se espera indefinidamente a fuentes sin respuesta. El orden de llegada de los datos y la capacidad del dispositivo pueden cambiar el resultado.

Si no se confirma una opción disponible en castellano, el iPhone muestra «Elegir fuente» junto a «Reintentar». En tvOS el aviso acompaña a la lista de fuentes del mismo título o episodio. La elección manual solo afecta a esa reproducción. La prueba local en `tests/mpgc/selector.c` simula tres ofertas de español latino e inglés y una solo de inglés, con y sin una pista de España confirmada, sin contactar con dispositivos ni pares.
