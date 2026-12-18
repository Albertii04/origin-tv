# Privacidad de los directos de MPGC.TV 4.33

Revisión de Outpace `e26e8539cca7c48c8c809734f88173d23e0fe9b4`, fijada en `build.sh`. El alcance es el motor de directos. Las películas y las series usan otro motor.

## Estado de la app

El adaptador `mpgc.rs` crea una identidad aleatoria por sesión y desactiva la entrega recíproca de fragmentos. El servidor de vídeo solo escucha en la interfaz local. Las conexiones a los pares se inician antes de que el reproductor abra ese servidor. Por tanto, probar una señal ya puede exponer la dirección de salida.

La app usa directamente `AceProvider` y no instala el proxy del ejecutable de Outpace. El identificador de par y el campo IP del anuncio UDP son datos de aplicación. Cambiarlos no altera la dirección que el otro extremo observa. El campo `yourip` del saludo describe al destinatario. En TCP las respuestas deben poder volver al iniciador.

## Qué cubre el intermediario del motor

| Ruta | Comportamiento revisado |
| --- | --- |
| Pares TCP | `live_session/peer.rs` usa `proxy::connect_peer`. En modo permanente se abre una conexión SOCKS5. |
| Catálogo | `proxy::connect_catalog` conserva el nombre para que lo resuelva el intermediario. |
| Tracker UDP | `discover.rs` resuelve primero el nombre. Si SOCKS5 rechaza UDP ASSOCIATE, el motor deshabilita esos anuncios sin reintento directo. |
| DHT y anuncio de puerto entrante | Se omiten cuando el proxy está activo. Puede haber menos pares disponibles. |
| Otras peticiones de la app | El proxy de Outpace no cubre automáticamente Swift, la guía, el reproductor ni el motor de películas. |

La configuración se instala una vez por proceso. El modo de respaldo arranca por la conexión directa. SOCKS5 por sí solo no cifra el enlace con el servidor y el operador de ese servidor conoce la conexión entrante. Un intermediario doméstico comparte la salida de casa.

## Comprobación reproducible

Con un clon local de Outpace que contenga la revisión indicada y las dependencias de Cargo en caché, desde la raíz de MPGC.TV se puede ejecutar lo siguiente.

```sh
tools/apple/outpace/privacy-test.sh /ruta/al/clon/outpace-engine stock
tools/apple/outpace/privacy-test.sh /ruta/al/clon/outpace-engine numeric
```

El script usa una copia temporal del código, Cargo en modo offline y un proceso por prueba de instalación del proxy. El modo `numeric` aplica en esa copia el parche experimental `privacy-dns.patch`. No forma parte de las compilaciones de iPhone ni Apple TV.

- El par simulado observa el socket del intermediario. Al cerrarlo fallan las nuevas conexiones de par y de host, aunque el destino sigue escuchando.
- En modo de respaldo el primer socket es directo.
- Con un nombre de tracker, el resolvedor inyectado recibe una llamada en la versión original. Esta prueba mide la invocación del resolvedor, no paquetes DNS reales. El parche exige IPv4 numérica para ese camino y descarta los nombres. El tracker por defecto de Outpace usa un nombre y se perdería. El rechazo de UDP se ensaya con un servidor local.
- Las pruebas no miden el anonimato, el rendimiento de una retransmisión, la dirección pública tras NAT ni posibles reconexiones de iOS o tvOS. No se usaron cuentas, servidores externos de salida ni partidos.

Antes de valorar un despliegue habría que verificar en una red de pruebas controlada las salidas IPv4, IPv6 y DNS, los cambios de red y la suspensión de la app. Sin una salida independiente y de confianza, el parche no cambia la dirección pública.

## Revisión del 18 de diciembre de 2026

### Cambios posteriores a la 4.33 instalada

En la biblioteca integrada en Apple, la cabecera firmada indica que no se escucha en ningún puerto P2P. Aunque el constructor recibía cero, Outpace leía el valor global 8621 al preparar el saludo. La app solo necesita el servidor local de vídeo. El cero en la cabecera describe esa configuración y no filtra el tráfico de red.

El parche de compilación `apple-logs.patch` evita que la macro operativa de Outpace escriba en la consola. Se conserva la evaluación de sus argumentos. También se retiró la escritura del nombre de canal y el número de señal en la consola de tvOS. El selector conserva los resultados en memoria. Esto reduce la información disponible para diagnosticar fallos. Otros componentes del sistema y la app pueden generar sus propios registros.

Para repetir la prueba en Mac con las dependencias de Rust ya descargadas, ejecuta `tools/apple/outpace/embedded-test.sh /ruta/al/clon/outpace-engine`. Inspecciona la cabecera codificada y firmada, comprueba que la consola no contiene el marcador de prueba y verifica el control de emisiones atrasadas. Esta prueba no inicia un directo.

### Motores comparados

- [Outpace e26e853](https://github.com/outpace-stream/outpace-engine/tree/e26e8539cca7c48c8c809734f88173d23e0fe9b4). La revisión fijada coincidía con la rama principal al analizarla. Sigue siendo la opción recomendada para conservar iOS, tvOS y el control de la subida.
- [CanalPeer 8874ded](https://github.com/pineda89/canalpeer/tree/8874dedcd18267fd3e93b55d2deddfd881df037c). Motor independiente en Go. El cliente iOS configura la ruta automática de forma predeterminada. Se probaron ocho casos locales de `core/route` con túnel simulado, incluidos caída, reconexión y memoria de selección. El modo permanente devuelve un error al fallar, mientras que el automático admite salida directa. El proxy local en `core/route/socks.go` solo ofrece CONNECT. No proporciona el transporte UDP que usa Outpace para los trackers. No se conectó con WARP ni se registró un dispositivo.
- En CanalPeer, `core/mobile/session.go` no activa `NoSeed` al crear la sesión de directo. La app intenta informar de aperturas con identificador de instalación, plataforma y versión, y envía el identificador de contenido en otro evento de reproducción. Véanse [estadísticas](https://github.com/pineda89/canalpeer/blob/8874dedcd18267fd3e93b55d2deddfd881df037c/core/stats/stats.go) y [política de selección de ruta](https://github.com/pineda89/canalpeer/blob/8874dedcd18267fd3e93b55d2deddfd881df037c/core/route/route.go). Estas llamadas pertenecen al cliente y no son un requisito del protocolo.
- [Open OTT Play d0bf332](https://github.com/open-ott-play/outpace-acestream/tree/d0bf33207cd0596bbb419f7428bda0a1d4a2a5c9). Derivado de Outpace. En esta revisión no se encontró una ventaja de privacidad sobre el transporte del proyecto principal.
- [Motor oficial](https://docs.acestream.net/developers/start-playback/) y [Acexy](https://github.com/Javinator9889/acexy). La salida HTTP hacia el reproductor o la multiplexación de sesiones no cambia por sí misma la dirección con la que el motor se conecta a otros pares.

La propiedad útil para una futura ruta protegida es que, si se pierde el transporte, se detenga la sesión sin intentar una conexión directa. El programa instalado sigue saliendo por la red habitual. No se ha añadido un intermediario ni se ha probado la cobertura de un túnel real. [Cloudflare también documenta los límites de WARP](https://developers.cloudflare.com/warp-client/warp-modes/).
