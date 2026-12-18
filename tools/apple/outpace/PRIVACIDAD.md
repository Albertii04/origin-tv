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
