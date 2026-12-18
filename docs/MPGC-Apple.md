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
