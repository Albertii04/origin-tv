# Outpace para MPGC.TV

El adaptador enlaza [Outpace 1.5.1](https://github.com/outpace-stream/outpace-engine/tree/e26e8539cca7c48c8c809734f88173d23e0fe9b4) (AGPL-3.0-or-later) como biblioteca estática para iPhone y Apple TV físicos. Se mantiene separado de libsbengine. La compilación habitual sin la variable de entorno conserva el reproductor original.

```sh
rustup toolchain install 1.93.0 --profile minimal --component rust-src
export MPGC_OUTPACE_DIR="$PWD/build/outpace"
bash tools/apple/outpace/build.sh
bash packaging/tvos/pack.sh
```

En TV en directo, selecciona Ace Stream e introduce un ID hexadecimal de 40 caracteres o un enlace acestream:// con ese ID. La selección automática puede abrir hasta tres sesiones en paralelo para comprobar señales, incluso antes de que aparezca la imagen. El motor pide al catálogo el descriptor del contenido y contacta con pares. Tu dirección IP será visible para otros participantes. El envío recíproco de vídeo se desactiva con with_seeding_enabled(false). El adaptador anuncia puerto de escucha cero y la biblioteca integrada omite los mensajes operativos del motor en la consola.

El cliente solicita el primer bloque con un límite de 60 segundos. El puerto temporal solo escucha en 127.0.0.1. El reproductor recibe MPEG-TS en una conexión con una ruta aleatoria de un solo uso. Salir cancela la tarea. No se incluye un catálogo de canales ni credenciales. Comprueba el idioma en las pistas disponibles de cada emisión.

Para probarlo usa una emisión en directo autorizada. Verifica que un ID inválido se rechace antes de conectar, que Cancelar vuelva a la guía y que tras abrir una emisión el tiempo avance. Una prueba local con vídeo sintético solo valida el transporte y el reproductor. La resolución pública del ID y el acceso a los pares requieren pruebas independientes.

## Selección por partido

Para activar la selección automática en una compilación personal, coloca MatchSources.plist en MPGC_OUTPACE_DIR antes del empaquetado. Es un array de hasta seis URL HTTPS de listas M3U de confianza con emisiones autorizadas. El archivo queda dentro de la aplicación y no debe contener secretos. Solo se extraen identificadores hexadecimales de Ace Stream de canales reconocidos, sin ejecutar complementos ni usar directamente las URL de los reproductores.

La ventana de selección va de cinco minutos antes del inicio a 135 minutos después. El canal se contrasta con la fecha y hora de Madrid y los dos equipos en Fútbol en la TV. Los números de canal se conservan. Se prueban hasta tres señales a la vez y se incorporan las siguientes cuando alguna falla. Outpace exige al menos 384 KiB y dos inicios de paquetes de vídeo del mismo PID. Los descriptores de audio español tienen prioridad. Si no se conoce el idioma, se esperan tres segundos adicionales cuando hay otras opciones. Un canal etiquetado solo con otro idioma se descarta. Esto no identifica el acento ni garantiza que el canal emita el partido anunciado.

La reproducción se comprueba por avance del reloj del decodificador. Si tras arrancar no avanza durante diez segundos y no está pausada, se busca otro candidato sin repetir los ya seleccionados. Un arranque sin avance tiene veinte segundos de margen. Al volver atrás se detiene la sesión.
