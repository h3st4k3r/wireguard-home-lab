---
date: 2026-02-17
draft: false
tags:
- vpn
- wireguard
- debian
- laboratorio
- ciberseguridad
title: Construyendo una VPN doméstica profesional con WireGuard en
  Debian
---

# Construyendo una VPN doméstica profesional con WireGuard en Debian

En este artículo vamos a construir una infraestructura VPN profesional
sobre Debian utilizando WireGuard, orientada a exponer un laboratorio
doméstico a Internet de forma controlada, minimizando superficie de
ataque y manteniendo el control completo del perímetro.

Todo el código necesario (scripts de instalación y generación de
clientes) se encuentra disponible en el siguiente repositorio:

https://github.com/h3st4k3r/wireguard-home-lab

El objetivo no es simplemente "hacer que funcione", sino diseñar una
arquitectura coherente, reproducible y técnicamente justificable.

## Objetivo del proyecto

Buscamos:

-   Acceder a nuestra red doméstica desde cualquier ubicación.
-   No exponer servicios internos directamente a Internet (como por ejemplo, una IA, ya sea Ollama y otro tipo...).
-   Permitir comunicación lateral entre clientes VPN.
-   Automatizar el despliegue.
-   Gestionar clientes de forma individualizada.
-   Integrar servicios internos como motores de IA.
-   Garantizar persistencia tras reinicios o cortes eléctricos.

## Arquitectura general

La topología final queda definida de la siguiente forma:

Internet\
↓\
Router (NAT UDP 51820)\
↓\
Servidor Debian (WireGuard + nftables)\
↓\
Red LAN 192.168.1.0/24\
↓\
Red VPN 10.20.0.0/24

Con esta arquitectura separamos claramente la red física doméstica de la red lógica VPN.
WireGuard opera en capa 3, lo que simplifica el modelo de enrutamiento y
evita complejidades asociadas al puenteo capa 2.

## Preparación del entorno

Requisitos previos:

-   Debian limpio.
-   Acceso root.
-   Router con redirección de puertos.
-   IP pública accesible.
-   Dominio DNS dinámico.

Instalamos dependencias:

``` bash
apt install wireguard nftables fail2ban unattended-upgrades auditd curl
```

Activamos el reenvío IP:

    net.ipv4.ip_forward=1

El servidor actuará como router entre 10.20.0.0/24 y 192.168.1.0/24.

## DNS dinámico con DuckDNS

En entornos domésticos, como es nuestra casa, la IP pública suele ser dinámica. Para evitar
tener que modificar configuraciones tras cada cambio, utilizamos
DuckDNS.

El script de instalación solicita:

-   Dominio (sin .duckdns.org)
-   Token de autenticación

Para obtener el token de autenticación debemos:

1.  Acceder a https://www.duckdns.org.
2.  Iniciar sesión.
3.  Crear un subdominio.
4.  Copiar el token personal.

El sistema implementa un servicio systemd + temporizador que actualiza
la IP pública cada cinco minutos mediante una llamada HTTP autenticada.

DuckDNS no actúa como túnel ni proxy. Solo resuelve dinámicamente la IP
del servidor.

Con el script de instalación queda esto contemplado y se prepara de forma automática.

## Script de instalación

El despliegue completo se realiza mediante:

install-vpn.sh

Este script:

1.  Instala dependencias.
2.  Genera claves del servidor.
3.  Configura la interfaz wg0.
4.  Aplica política firewall default drop.
5.  Configura NAT.
6.  Implementa DNS dinámico.
7.  Habilita persistencia vía systemd.

La ejecución es directa:

``` bash
bash install-vpn.sh
```

Durante la ejecución se solicitan:

-   Dominio DuckDNS.
-   Token DuckDNS.
-   Puerto WireGuard (por defecto 51820).
-   Red LAN (autodetección opcional).

Tras finalizar, el servidor queda completamente operativo.

## Firewall y control de tráfico

Se implementa nftables con política por defecto DROP.

Se distingue entre:

-   Protección del host (input).
-   Tránsito entre redes (forward).
-   Traducción de direcciones (nat).

Solo se expone UDP 51820. SSH únicamente es accesible desde LAN o desde
la VPN.

Se permite explícitamente:

-   VPN ↔ VPN.
-   VPN → LAN.

Esto significa que el servidor no limita puertos entre peers. Si un
servicio no responde, el problema reside en el host destino, no en el
firewall central.

## Gestión de clientes

Como el script funciona mediante certificados, no por contraseñas, la generación de nuevos peers se realiza mediante otro script:

add-peer.sh

Ejemplo:

root@r4sps3rv1337:\~# ls add-peer.sh client.conf install-vpn.sh
movil-wg0.conf windows-tocho-wg0.conf

Cada fichero \*-wg0.conf representa un cliente independiente.

Uso:

``` bash
./add-peer.sh movil 10.20.0.22
```

Cada cliente posee:

-   Clave privada única.
-   IP /32 dedicada.
-   Capacidad de revocación individual.

No existen credenciales compartidas y podemos asignar las IPs que queramos dentro de la red, para saber dónde tenemos cada una de nuestras máquinas. Por ejemplo, podemos usar 10.20.0.2, 10.20.0.22, 10.20.0.222 para nuestras máquinas habituales o lo que nos sea más cómodo.

## Modelo de cliente: split tunnel

El cliente WireGuard define:

AllowedIPs = 10.20.0.0/24, 192.168.1.0/24

Solo el tráfico hacia la red privada viaja por el túnel. El resto
utiliza la conexión local del dispositivo.

Esto reduce latencia y carga innecesaria sobre el servidor doméstico.

## Exposición de servicios internos

Un servicio como Ollama puede ejecutarse en:

10.20.0.222:11434

Desde cualquier cliente VPN:

``` bash
curl http://10.20.0.222:11434
```

El servicio no está expuesto a Internet. No requiere apertura adicional
en el router. Solo es accesible tras autenticación criptográfica.

Este patrón es ideal para:

-   Laboratorios ofensivos.
-   Paneles internos.
-   Motores de IA.
-   Infraestructura de pruebas.

## Persistencia y resiliencia

Se habilitan:

``` bash
systemctl enable wg-quick@wg0
systemctl enable nftables
systemctl enable duckdns.timer
systemctl enable fail2ban
systemctl enable auditd
```

Tras un reinicio:

1.  Arranca red.
2.  Se aplica firewall.
3.  Se levanta WireGuard.
4.  Se actualiza DNS.
5.  La VPN vuelve a estar disponible.

No requiere intervención manual.

## Modelo de amenazas

Amenazas consideradas:

-   Escaneo automatizado.
-   Fuerza bruta.
-   Enumeración de servicios.
-   Cambio de IP pública.

Mitigaciones:

-   Exposición mínima.
-   Autenticación por clave.
-   Política DROP.
-   SSH no expuesto a Internet.
-   DNS dinámico automatizado.

Siempre podemos implementar más medidas de seguridad y, por favor, cualquier mejora o sugerencia será bienvenida.

## Conclusión

Se ha construido una infraestructura VPN doméstica con mentalidad
profesional:

-   Superficie pública mínima.
-   Gestión individual de clientes.
-   Arquitectura enrutada clara.
-   Persistencia garantizada.
-   Exposición controlada de servicios internos.

No depende de VPS externos. No utiliza túneles propietarios. No expone
servicios innecesarios.

Es una infraestructura doméstica diseñada con criterios de
ciberseguridad realistas y mínimos, que siempre serán mejor que abrir nuestro puerto con el servicio a todo internet.


-----


# WireGuard Home Lab: Secure Home VPN Infrastructure on Debian

## Overview

Professional home VPN infrastructure based on WireGuard and Debian,
including automated hardening, restrictive firewall configuration,
dynamic DNS integration (DuckDNS), and per-client key management for
secure access to internal lab services.

## Description

This project provides a reproducible and security-focused implementation
of a home VPN infrastructure using WireGuard on Debian.

The goal is not simply to enable remote access, but to build a
controlled, minimal-exposure perimeter that allows secure access to
internal lab environments without directly exposing services to the
public Internet.

### Key Features

-   Single exposed UDP port (51820).
-   Default-deny firewall policy using nftables.
-   SSH restricted to LAN and VPN only.
-   Routed layer 3 architecture (no layer 2 bridging).
-   Lateral communication between VPN peers.
-   Automated dynamic DNS updates via DuckDNS.
-   Persistent configuration through systemd.
-   Individual peer key generation and revocation.
-   Support for secure access to internal services such as AI engines,
    test environments, or security labs.

### Architecture Overview

Internet\
↓\
Router (NAT UDP 51820)\
↓\
Debian Server (WireGuard + nftables)\
↓\
LAN 192.168.1.0/24\
↓\
VPN Network 10.20.0.0/24

The server acts as a layer 3 router between the VPN network and the
local LAN, with explicit traffic control enforced via nftables.

### Deployment Model

The infrastructure is deployed through two scripts:

-   `install-vpn.sh`\
    Automates system preparation, firewall configuration, WireGuard
    setup, dynamic DNS integration, and service persistence.

-   `add-peer.sh`\
    Generates new client configurations, assigns dedicated /32
    addresses, and updates the server configuration accordingly.

Each peer receives an independent key pair and can be revoked
individually without impacting other clients.

### Security Model

The design follows a minimal exposure principle:

-   Only WireGuard UDP port is exposed publicly.
-   No SSH exposure to the Internet.
-   No web panels.
-   No external relay services.
-   No layer 2 broadcast extension.

Authentication is strictly cryptographic, based on public/private key
pairs.

------------------------------------------------------------------------

## Mini Article

### Building a Professional-Grade Home VPN with WireGuard and Debian

Setting up a VPN at home is straightforward. Designing one with a
defensible security posture is something else entirely.

This project demonstrates how to build a home VPN infrastructure using
WireGuard on Debian, with a clear focus on reducing attack surface,
enforcing explicit traffic control, and enabling secure exposure of
internal lab services.

The architecture deliberately exposes only a single UDP port (51820) to
the public Internet. There are no web dashboards, no SSH open to the
world, and no unnecessary services running on the perimeter host.
Authentication is handled exclusively through WireGuard's cryptographic
model.

Rather than bridging networks at layer 2, the system uses routed layer 3
segmentation. The VPN network (10.20.0.0/24) is logically separated from
the physical LAN (192.168.1.0/24), with nftables enforcing strict
default-deny policies.

Dynamic DNS integration via DuckDNS ensures resilience against
residential IP changes without introducing external proxy dependencies.
Systemd services guarantee persistence after reboot or power loss.

Client management is fully automated. Each peer receives its own key
pair and dedicated /32 address, allowing granular revocation and clean
lifecycle control.

One of the most practical outcomes of this design is the ability to
expose internal services securely. AI engines such as Ollama, internal
dashboards, offensive lab machines, or development environments can
remain completely private while being accessible from anywhere through
authenticated VPN access.

This is not just a home VPN. It is a controlled perimeter architecture
designed with professional security principles, implemented using open
technologies and minimal moving parts.
