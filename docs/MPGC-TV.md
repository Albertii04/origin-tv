# MPGC.TV para Apple TV

La app se instala con el identificador `tv.mpgc.app`. Origin conserva sus datos. En el primer inicio puedes explorar las portadas y la televisión en abierto. Elige **Vincular Stremio** y sigue las instrucciones en tu dispositivo para acceder a tu cuenta. Atrás vuelve a Inicio desde la pantalla de vinculación. La compilación sin claves no habilita el acceso a cuentas de Nuvio.

## Uso con el mando

- Inicio, las plataformas y la guía usan UIKit, el motor de foco de tvOS y carátulas que responden al dedo. Se respeta Reducir movimiento. Las fichas, las secciones de películas, series y anime, el reproductor y los ajustes conservan las pantallas de Origin.
- En una plataforma, filtra por formato y género, cambia el orden o busca en los títulos recibidos. **Todo** borra los filtros. **Inicio** o Atrás vuelve al selector. Tras vincular tu cuenta, **Inicio → Filas de mis complementos** abre la portada clásica. Pulsa Atrás desde su barra superior para salir.
- En **En directo**, elige una emisión actual. También puedes buscar por canal o por programa y consultar los siguientes horarios. Deportes se identifica por categoría y palabras del título, por lo que puede incluir repeticiones. **Mis canales** abre las fuentes de TV de los complementos compatibles cuando existen.
- Los listados de [Cinemeta](https://v3-cinemeta.strem.io/manifest.json) y del [complemento de plataformas](https://7a82163c306e-stremio-netflix-catalog-addon.baby-beamup.club/manifest.json) contienen metadatos de terceros. La primera página de cada tipo puede omitir títulos, incluir otros países o mostrar títulos en inglés. La disponibilidad de reproducción depende de las fuentes configuradas.
- [TDTChannels](https://www.tdtchannels.com/) aporta la lista pública de canales y la guía XMLTV. Al elegir una emisión se comprueban hasta cuatro manifiestos HTTPS del canal y se entrega al reproductor el que anuncia el mayor ancho de banda. El servidor puede imponer restricciones y una respuesta válida no garantiza la reproducción completa. Usa solo fuentes autorizadas. El uso de P2P puede exponer tu dirección IP a otros participantes.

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
