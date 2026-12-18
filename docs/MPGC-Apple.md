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

## Alcance de la primera versión para iPhone

Incluye el catálogo, la búsqueda por título, las plataformas, las fichas, los episodios, las fuentes automáticas y manuales, el acceso a Stremio, los canales con selección por pulsación larga y los reproductores AVKit y mpv. Los complementos de reproducción y la biblioteca se leen desde Stremio. Los cambios de lista y el progreso se guardan en el dispositivo. Todavía faltan la escritura de progreso en la cuenta, los perfiles múltiples, la guía completa de competiciones y la equivalencia de todos los ajustes y controles avanzados con tvOS.
