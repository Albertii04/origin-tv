# Outpace para MPGC.TV

El adaptador enlaza [Outpace 1.5.1](https://github.com/outpace-stream/outpace-engine/tree/e26e8539cca7c48c8c809734f88173d23e0fe9b4) (AGPL-3.0-or-later) como biblioteca estática para Apple TV físico. Se mantiene separado de libsbengine. La compilación habitual sin la variable de entorno conserva el reproductor original.

```sh
rustup toolchain install 1.93.0 --profile minimal --component rust-src
export MPGC_OUTPACE_DIR="$PWD/build/outpace"
bash tools/apple/outpace/build.sh
bash packaging/tvos/pack.sh
```

En TV en directo, selecciona Ace Stream e introduce un ID hexadecimal de 40 caracteres o un enlace acestream:// con ese ID. Solo se abre la sesión al pulsar Reproducir. El motor pide al catálogo el descriptor del contenido y contacta con pares. Tu dirección IP será visible para otros participantes. La subida de contenido se desactiva con with_seeding_enabled(false).

El cliente solicita el primer bloque con un límite de 60 segundos. El puerto temporal solo escucha en 127.0.0.1. El reproductor recibe MPEG-TS en una conexión con una ruta aleatoria de un solo uso. Salir cancela la tarea. No se incluye un catálogo de canales ni credenciales. Comprueba el idioma en las pistas disponibles de cada emisión.

Para probarlo usa una emisión en directo autorizada. Verifica que un ID inválido se rechace antes de conectar, que Cancelar vuelva a la guía y que tras abrir una emisión el tiempo avance. Una prueba local con vídeo sintético solo valida el transporte y el reproductor. La resolución pública del ID y el acceso a los pares requieren pruebas independientes.
