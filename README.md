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
