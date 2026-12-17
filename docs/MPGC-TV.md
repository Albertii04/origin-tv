# MPGC.TV para Apple TV

La app se instala con el identificador `tv.mpgc.app`. Origin conserva sus datos. En el primer inicio puedes explorar las portadas y la televisión en abierto. Elige **Vincular Stremio** y sigue las instrucciones en tu dispositivo para acceder a tu cuenta. Atrás vuelve a Inicio desde la pantalla de vinculación. La compilación sin claves no habilita el acceso a cuentas de Nuvio.

## Uso con el mando

- Inicio y los catálogos de plataformas usan colecciones de UIKit. Al descansar sobre una carátula, se abre en horizontal. Si hay tráiler, se reproduce en silencio mediante AVFoundation. Reducir movimiento desactiva esta animación en Inicio.
- Películas, Series y Anime conservan la distribución de Origin. La fila, la expansión de la portada, la sinopsis, el reparto, las temporadas, los episodios, las reseñas y los menús siguen sus modelos originales. La previsualización depende de las preferencias del perfil y de que exista un vídeo reproducible.
- El botón central abre el elemento. La pulsación larga conserva las acciones de Origin. El botón Atrás cierra el panel o recupera el nivel anterior. En las vistas nativas la sensibilidad depende del motor de foco de tvOS. El ajuste de gestos del motor antiguo solo afecta a la entrada que aún pasa por SDL.
- En una plataforma, filtra por formato y género, cambia el orden o busca en los títulos recibidos. **Todo** borra los filtros. **Inicio** o Atrás vuelve al selector. Tras vincular tu cuenta, **Inicio → Filas de mis complementos** abre la portada clásica. Pulsa Atrás desde su barra superior para salir.
- En **En directo**, elige una emisión actual. También puedes buscar por canal o por programa y consultar los siguientes horarios. Deportes se identifica por categoría y palabras del título, por lo que puede incluir repeticiones. **Mis canales** abre las fuentes de TV de los complementos compatibles cuando existen.
- Los listados de [Cinemeta](https://v3-cinemeta.strem.io/manifest.json) y del [complemento de plataformas](https://7a82163c306e-stremio-netflix-catalog-addon.baby-beamup.club/manifest.json) contienen metadatos de terceros. La primera página de cada tipo puede omitir títulos, incluir otros países o mostrar títulos en inglés. La disponibilidad de reproducción depende de las fuentes configuradas.
- [TDTChannels](https://www.tdtchannels.com/) aporta la lista pública de canales y la guía XMLTV. Al elegir una emisión se comprueban hasta cuatro manifiestos HTTPS del canal y se entrega al reproductor el que anuncia el mayor ancho de banda. El servidor puede imponer restricciones y una respuesta válida no garantiza la reproducción completa. Usa solo fuentes autorizadas. El uso de P2P puede exponer tu dirección IP a otros participantes.

## Arquitectura de la interfaz

[MPGCTV.m](../src/platform/tvos/MPGCTV.m) gestiona Inicio, la guía y los catálogos por proveedor. [NativeScene.m](../src/platform/tvos/NativeScene.m) reutiliza vistas de UIKit para las demás pantallas. Los modelos C comparten geometría, imágenes, textos y estado de selección. UIKit mantiene los botones, el foco, las carátulas, las etiquetas y los paneles. El motor de Origin conserva el orden de navegación y el diseño de cada pantalla. Al añadir una acción, registra su rectángulo, su estado de foco y su nombre accesible con `hit_control` o `mp_player_target`.

Los directos HLS de la guía se abren en AVPlayerViewController. La opción **Abrir con controles avanzados** cambia al reproductor de Origin. Para películas, episodios, enlaces P2P y subtítulos avanzados se mantienen libmpv y la capa de vídeo de SDL/OpenGL. Los controles de reproducción usan UIKit, SF Symbols y UIProgressView. Los efectos de composición que aún requieren la GPU, el arranque y determinados recursos gráficos conservan código de Origin. Algunos diálogos agrupan varias acciones en un destino de foco y se manejan con la lógica direccional original.

## Pruebas en Apple TV

Usa un perfil de prueba para evitar que las pruebas de reproducción modifiquen el historial personal.

1. Abre Películas y baja a una fila. Pasa de una carátula a otra y comprueba que la ficha horizontal y el tráiler corresponden al mismo título.
2. En una serie, elige una temporada y un episodio. Abre las fuentes y vuelve atrás. Verifica que el mando regresa al episodio correcto.
3. Recorre Anime, Mi lista, Buscar y Ajustes. Abre el teclado y ciérralo. Verifica que el mando recupera el foco.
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
