# Balandro y Alfa en MPGC.TV

## Uso en el Apple TV

Abre una película y deja el foco en **Reproducir**. Junto al botón verás los resultados de Balandro y Alfa que se han podido identificar. Si ningún canal aporta enlaces, sigue disponible la búsqueda habitual de Stremio.

- Pulsa **Reproducir** o **Reanudar** para usar la selección automática. Si prefieres otro idioma para ese título, elige el altavoz de la ficha antes de reproducir.
- Mantén pulsado **OK** sobre el botón para abrir todas las fuentes. La lista muestra el canal, el proveedor y los datos de calidad e idioma que publica cada canal.
- En **Ajustes → Reproducción** puedes desactivar Balandro y Alfa de forma independiente. Ambos están activos de forma predeterminada en esta compilación. Estos ajustes pertenecen al Apple TV. La lista de complementos de la cuenta de Stremio queda intacta.

El recuento refleja archivos encontrados. La disponibilidad de pares cambia y el idioma anunciado puede ser incorrecto. Con selección automática por idioma, el motor intenta comprobar hasta cuatro candidatos P2P simultáneamente al reproducir. Si la cabecera permite leer las pistas, descarta el audio incompatible. Cuando el archivo solo identifica el audio como español, puede ser imposible distinguir entre castellano y latino sin escucharlo. VOSE indica subtítulos en español.

## Cobertura de la compilación 4.12

Son adaptadores en Swift que se ejecutan en el Apple TV. No necesitas instalar Kodi, tener el Mac encendido ni configurar un servidor intermedio. Se admiten películas y episodios con identificador de IMDb. Los episodios necesitan temporada y número exactos. La televisión en directo, los avances y los vídeos con fuentes propias mantienen sus rutas habituales.

| Canal | Aparece en | Contenido que se procesa |
| --- | --- | --- |
| PelisYSeries | Balandro | Películas con varias filas de idioma y calidad. Se leen los enlaces magnet que ya figuran en las páginas correspondientes. |
| PásateATorrent | Balandro | Películas con descriptor público v1 de un solo vídeo. Se verifica el título y el año de la ficha y se contrasta el nombre interno del archivo. |
| PelisPanda | Balandro o Alfa | Películas y episodios con magnet explícito en el catálogo JSON. |
| MiTorrent | Alfa o Balandro | Películas y episodios con magnet en la página del título. |
| HackTorrent | Alfa o Balandro | Películas y episodios con magnet explícito en el catálogo JSON. |
| YTS | Alfa | Películas identificadas en la API de catálogo por el código IMDb exacto. El idioma publicado es orientativo. |

Los tres canales comunes se consultan una sola vez. Si desactivas un proveedor, el otro conserva los canales que también ofrece. Si varios canales devuelven el mismo archivo, solo se muestra la copia con la descripción de audio y calidad más útil. El selector automático también compara los identificadores de los archivos P2P con los de tus complementos de Stremio. Conserva los índices distintos de un paquete.

No se ejecutan los paquetes Python de Kodi. Quedan fuera el resto de sus canales, los acortadores que exigen interacción, los reproductores incrustados, las páginas con inicio de sesión o verificaciones interactivas y las descargas que requieren ejecutar scripts externos. La disponibilidad depende del catálogo, el dominio y la red.

## Privacidad y funcionamiento

Al abrir la ficha se envían consultas HTTPS a los canales activos. Según el canal pueden contener el título, el año o el identificador de IMDb. Si falta información, la app consulta Cinemeta y usa el identificador de TMDB para buscar el título en castellano. Estas consultas no incluyen credenciales de Stremio ni de Apple. Los sitios consultados pueden ver la dirección IP del dispositivo.

La ficha solo solicita metadatos. Los descriptores de PásateATorrent se procesan en memoria. Al pulsar Reproducir, la comprobación P2P intercambia datos con pares y puede exponer tu IP a otros participantes incluso si el reproductor termina eligiendo otro archivo. Usa fuentes que tengas derecho a reproducir.

La búsqueda tiene un plazo de siete segundos y conserva los canales que hayan contestado. La ficha y el reproductor comparten el trabajo en curso. Los resultados se reutilizan en memoria durante cuatro minutos, los parciales durante treinta segundos y las búsquedas vacías durante quince segundos. La caché se separa por cuenta, perfil, vídeo y proveedores activos. El historial de reproducción se guarda mediante el mecanismo normal de la app.

## Mantenimiento

Se estudiaron los paquetes GPLv3 [Balandro 4.0.35 del equipo Balandro](https://repobal.github.io/base/) y [Alfa 3.12.4 del equipo Alfa](https://github.com/alfa-addon/addon). Los módulos de referencia están en la carpeta `channels` de cada paquete. La implementación propia se limita a búsqueda y lectura de metadatos. YTS usa una consulta por IMDb a la API del catálogo y los canales compartidos utilizan una sola conexión lógica por búsqueda.

| Referencia | SHA-256 del paquete consultado |
| --- | --- |
| [Balandro](https://repobal.github.io/base/plugin.video.balandro-4.0.35.zip) | `ea38c82ad272c1f638fe5e2e467c43c87a6e8afc46e4cab7a085fcf0072a4c92` |
| [Alfa](https://raw.githubusercontent.com/alfa-addon/alfa-repo/master/plugin.video.alfa/plugin.video.alfa-3.12.4.zip) | `3cf0055ec9e3367a4bdd586524509ac52283c19edf5830ad04537ead9cb22969` |

- [SourceChannels.swift](../src/platform/tvos/SourceChannels.swift) contiene las consultas de cada canal. [SourceTorrent.swift](../src/platform/tvos/SourceTorrent.swift) valida los descriptores.
- [SourceTransport.swift](../src/platform/tvos/SourceTransport.swift) limita los destinos, el tiempo, las redirecciones y el tamaño de las respuestas. [SourceModels.swift](../src/platform/tvos/SourceModels.swift) compara las identidades y convierte los resultados.
- [SourceLookup.swift](../src/platform/tvos/SourceLookup.swift) coordina las búsquedas. [stremio.c](../src/core/stremio.c) integra los dos grupos en los flujos de reproducción automática, selección manual y reanudación.
- [El parche de tvOS](../tools/engine/tvos/tvos.patch) evita que una comprobación pause otra antes de recibir los metadatos. Al cambiarlo se debe reconstruir el motor según [la guía de compilación](MPGC-TV.md).
- Ejecuta `bash tests/mpgc/run.sh` en macOS con Xcode y las dependencias del proyecto. Las pruebas de adaptadores usan datos sintéticos sin conexiones de red. `bash tests/mpgc/release.sh /ruta/a/Origin.app` comprueba la firma y que el paquete contiene el motor y los dos proveedores.
