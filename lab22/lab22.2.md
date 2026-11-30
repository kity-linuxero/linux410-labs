# Laboratorio 22.2 - VPN con WireGuard entre Debian y Rocky

## Objetivo

- Armar la red interna entre la VM Debian y la VM Rocky, con la dirección de la VM Debian persistente.
- Instalar WireGuard en las dos VM, generar las claves y configurar un túnel entre ellas.
- Abrir en el firewall de la VM Debian solo lo necesario y ver qué pasa cuando falta el puerto de WireGuard.
- Publicar un servidor web en la VM Debian solo por el túnel y comprobar desde la VM Rocky que por la red común no se llega.
- Dejar el túnel levantado al arrancar y comprobarlo después de reiniciar las dos VM.

### Punto de partida

- La VM Debian del curso, con la cuenta administradora (por ejemplo `cristian`) y el acceso por SSH del [Laboratorio 3](../lab3/lab3.md) (puerto 2222).
- La VM Rocky Linux, con la cuenta `usuario` (contraseña `linux410`) y acceso por SSH en el puerto 2223.

No hace falta haber hecho otros laboratorios: lo que se instala y se configura acá se crea en el laboratorio, y los pasos andan también si ya tenés la red, ufw o nginx de los Laboratorios 21.1 y 21.2. Al terminar queda armado, sin limpieza. La teoría está en la [clase 23](https://linux.idepba.com.ar/clase23.html).

> [!IMPORTANT]
> **¿No tenés la VM Rocky?** Descargá `Lab_Rocky.ova` y `Lab_Rocky.ova.sha256` de [linux-files.idep.atepba.org.ar](https://linux-files.idep.atepba.org.ar/) y seguí los pasos 2 a 4 del [Laboratorio 10.2](../lab10/lab10.2.md): comprobar la descarga, importar la VM e iniciarla. Hacen falta unos 6 GB libres en la anfitriona. Si la VM Rocky ya tiene reglas de reenvío de otros laboratorios, no las toques.

> [!WARNING]
> Vas a activar un firewall en la VM Debian y vas a reiniciar las dos VM. El firewall se activa después de permitir SSH, para no quedarte sin acceso: el paso 4 va en orden por eso. En la VM Rocky, `dnf` puede actualizar paquetes de `systemd` además de instalar WireGuard (lo avisa antes de confirmar). Conviene tomar una instantánea de las dos VM antes de empezar.

> [!NOTE]
> Reemplazá `cristian` por tu usuario. Las fechas, los tiempos, los puertos al azar, los identificadores y las claves de tus salidas van a ser otros: cada VM genera sus propias claves. Las salidas de `apt` y `dnf` están recortadas: se muestra lo que se instala y se omite el progreso.

### Qué vamos a armar

Hay dos redes. La red interna `redcurso` une las dos VM, igual que en el Laboratorio 21. Encima, WireGuard crea una interfaz nueva, `wg0`, con otra red privada, `10.8.0.0/24`. Todo lo que se mande a una dirección `10.8.0.x` viaja cifrado por la red interna hasta la otra VM.

| VM | Papel | Placa | Dirección | Dirección en el túnel (`wg0`) |
| :--- | :--- | :--- | :--- | :--- |
| Debian | espera la conexión y publica nginx | `enp0s8` (red `redcurso`) | `192.168.50.10/24` | `10.8.0.1/24` |
| Rocky | inicia el túnel | `enp0s8` (red `redcurso`) | `192.168.50.20/24` | `10.8.0.2/24` |

En WireGuard los dos extremos son iguales: se llaman pares o _peers_. Igual, uno hace de servidor y el otro de cliente. Acá la VM Debian es el servidor: espera en el puerto 51820/udp. La VM Rocky es el cliente: inicia la conexión, porque tiene escrita la dirección del servidor.

Cada paso dice dónde se trabaja:

- **En la VM Debian.** Una terminal con `ssh -p 2222 cristian@localhost`. El prompt dice `cristian@lab2-vm`.
- **En la VM Rocky.** Una terminal con `ssh -p 2223 usuario@localhost`. El prompt dice `[usuario@localhost ~]$`.
- **En la anfitriona.** La terminal de tu equipo (PowerShell en Windows), solo para VirtualBox.

## 0. Preparación: la red interna

> [!TIP]
> **¿Hiciste el [Laboratorio 21.1](../lab21/lab21.1.md) o el [21.2](../lab21/lab21.2.md) y dejaste la red armada?** Salteá a «La dirección de cada VM» si tus VM no se reiniciaron desde entonces, o repetí solo lo que falte: `ip -br -4 a show enp0s8` tiene que mostrar `192.168.50.10/24` en la VM Debian y `192.168.50.20/24` en la VM Rocky. En la VM Debian la dirección del 21.1 se puso con `ip` y se pierde al reiniciar: acá la dejamos escrita en un archivo para que dure, y sirve aunque ya esté puesta.

La segunda placa de cada VM se agrega como en el [paso 0 del Laboratorio 21.1](../lab21/lab21.1.md#la-segunda-placa-en-virtualbox), que a su vez sigue el [Laboratorio 17](../lab17/lab17.md#1-la-red-interna): con las dos VM apagadas, el Adaptador 2 conectado a la **Red interna** con el nombre `redcurso`. Si ya lo tenés en las dos, salteá esa parte. Por línea de comandos, con las VM apagadas, en la anfitriona (cambiá `Lab2` y `Lab_Rocky` por los nombres de tus VM):

```bash
VBoxManage modifyvm Lab2 --nic2 intnet --intnet2 redcurso
VBoxManage modifyvm Lab_Rocky --nic2 intnet --intnet2 redcurso
```

Encendé las dos VM y entrá a cada una por SSH, en dos terminales de la anfitriona.

### La dirección de cada VM

Este laboratorio reinicia las dos VM. Por eso la dirección de la VM Debian no puede quedar solo puesta con `ip`: se perdería. En Debian, el archivo `/etc/network/interfaces.d/redcurso` la deja fija en cada arranque.

**En la VM Debian.** Escribimos el archivo y levantamos la placa. `ip addr flush` borra una dirección puesta antes a mano y `ifup --force` aplica el archivo aunque el sistema crea que la placa ya está configurada:

```bash
printf 'auto enp0s8\niface enp0s8 inet static\n    address 192.168.50.10/24\n' | sudo tee /etc/network/interfaces.d/redcurso
sudo ip addr flush dev enp0s8
sudo ifup --force enp0s8
ip -br -4 a show enp0s8
```

```text
auto enp0s8
iface enp0s8 inet static
    address 192.168.50.10/24
enp0s8           UP             192.168.50.10/24
```

Si la primera vez dice `DOWN`, esperá un segundo y repetí el último comando.

**En la VM Rocky.** La dirección va en una conexión de NetworkManager que llamamos `redcurso`, y ya es persistente. El primer comando la crea solo si no existe, para no duplicarla si venís del Laboratorio 21:

```bash
nmcli con show redcurso >/dev/null 2>&1 || sudo nmcli con add type ethernet ifname enp0s8 con-name redcurso ipv4.method manual ipv4.addresses 192.168.50.20/24 ipv6.method disabled
sudo nmcli con up redcurso
ip -br -4 a show enp0s8
```

```text
Conexión «redcurso» (c3ff1a6e-1c0c-488c-8996-e76ef7d54d2d) añadida con éxito.
Conexión activada con éxito (ruta activa D-Bus: /org/freedesktop/NetworkManager/ActiveConnection/4)
enp0s8           UP             192.168.50.20/24
```

Si la conexión ya existía, no se imprime la línea `añadida con éxito`.

### Los nombres `debian` y `rocky`

Para escribir `debian` y `rocky` en lugar de las direcciones, se anotan en `/etc/hosts`. **En las dos VM**, primero mirá si ya están:

```bash
grep "^192.168.50." /etc/hosts
```

Si imprime las dos líneas (`192.168.50.10 debian` y `192.168.50.20 rocky`), seguí con «Comprobar». Si no imprime nada, agregalas, en las dos VM:

```bash
printf '192.168.50.10 debian\n192.168.50.20 rocky\n' | sudo tee -a /etc/hosts
```

```text
192.168.50.10 debian
192.168.50.20 rocky
```

### Comprobar

**En la VM Debian:**

```bash
ping -c 2 rocky
```

```text
PING rocky (192.168.50.20) 56(84) bytes of data.
64 bytes from rocky (192.168.50.20): icmp_seq=1 ttl=64 time=1.85 ms
64 bytes from rocky (192.168.50.20): icmp_seq=2 ttl=64 time=1.12 ms

--- rocky ping statistics ---
2 packets transmitted, 2 received, 0% packet loss, time 1001ms
rtt min/avg/max/mdev = 1.115/1.481/1.848/0.366 ms
```

**En la VM Rocky:**

```bash
ping -c 2 debian
```

```text
PING debian (192.168.50.10) 56(84) bytes of data.
64 bytes from debian (192.168.50.10): icmp_seq=1 ttl=64 time=1.09 ms
64 bytes from debian (192.168.50.10): icmp_seq=2 ttl=64 time=1.84 ms

--- debian ping statistics ---
2 packets transmitted, 2 received, 0% packet loss, time 1002ms
rtt min/avg/max/mdev = 1.085/1.462/1.840/0.377 ms
```

Si no responde, revisá con `ip -br -4 a` que `enp0s8` tenga su dirección en las dos VM y que la red interna se llame `redcurso` en las dos.

## 1. Instalar WireGuard

WireGuard ya viene dentro del kernel de las dos VM. Falta el paquete `wireguard-tools`, que trae las órdenes `wg` (para ver y generar claves) y `wg-quick` (para levantar y bajar el túnel desde un archivo).

**En la VM Debian:**

```bash
sudo apt update
sudo apt install -y wireguard-tools
```

```text
Installing:
  wireguard-tools

Paquetes sugeridos:
  openresolv  | resolvconf

Summary:
  Upgrading: 0, Installing: 1, Removing: 0, Not Upgrading: 44
  Download size: 84,9 kB
  Space needed: 326 kB / 16,6 GB available
...
Configurando wireguard-tools (1.0.20210914-3) ...
```

**En la VM Rocky:**

```bash
sudo dnf install -y wireguard-tools
```

```text
Instalando:
 wireguard-tools       x86_64    1.0.20210914-4.el9          appstream    113 k
Actualizando:
 systemd               x86_64    252-79.el9_9.1.rocky.0.1    baseos       4.0 M
 systemd-libs          x86_64    252-79.el9_9.1.rocky.0.1    baseos       641 k
 systemd-pam           x86_64    252-79.el9_9.1.rocky.0.1    baseos       247 k
 systemd-rpm-macros    noarch    252-79.el9_9.1.rocky.0.1    baseos        35 k
 systemd-udev          x86_64    252-79.el9_9.1.rocky.0.1    baseos       1.9 M
Instalando dependencias:
 systemd-resolved      x86_64    252-79.el9_9.1.rocky.0.1    baseos       347 k

Resumen de la transacción
Instalar    2 Paquetes
Actualizar  5 Paquetes
...
¡Listo!
```

En la VM Rocky, `dnf` instala además `systemd-resolved` y actualiza cinco paquetes de `systemd`, porque `wireguard-tools` depende de la versión nueva. Es normal en esta VM. Los paquetes que se actualizan pueden ser otros en tu caso.

## 2. Generar las claves

Cada VM necesita un par de claves: una privada, que no sale de la VM, y una pública, que se le da al otro extremo. WireGuard identifica a cada par por su clave pública, de manera parecida a las claves SSH del [Laboratorio 17](../lab17/lab17.md).

La clave privada solo la tiene que leer root. `umask 077` hace que los archivos nuevos queden con permisos `600` (la [clase 9](https://linux.idepba.com.ar/clase9.html#/permisos_en_un_archivo) lo explica). `wg genkey` genera la privada y `wg pubkey` calcula la pública a partir de ella.

**En la VM Debian y en la VM Rocky**, el mismo comando:

```bash
sudo sh -c 'umask 077; mkdir -p /etc/wireguard; wg genkey | tee /etc/wireguard/privada.key | wg pubkey > /etc/wireguard/publica.key'
sudo ls -l /etc/wireguard
```

```text
total 8
-rw------- 1 root root 45 nov 29 23:52 privada.key
-rw------- 1 root root 45 nov 29 23:52 publica.key
```

Los dos archivos son de root y con permiso `600`. Si repetís el comando, genera claves nuevas y pisa las anteriores: entonces tenés que volver a copiar la pública al otro extremo.

Para escribir la configuración del otro lado necesitás la **clave pública** de cada VM. Mostrala en cada una:

```bash
sudo cat /etc/wireguard/publica.key
```

```text
sVPObdCB+fRz5DyXhv0fCZfTuatHj82ddJ21W3NwuF0=
```

Copiá el texto con el mouse (queda en el portapapeles de la terminal) y guardalo en un bloc de notas: en el paso siguiente pegás la clave de la VM Debian en la VM Rocky, y la de la VM Rocky en la VM Debian. La clave privada nunca se muestra ni se copia: el comando del paso siguiente la lee del archivo sin imprimirla.

## 3. Configurar el túnel

El archivo `/etc/wireguard/wg0.conf` define la interfaz `wg0`. Tiene dos partes:

- `[Interface]`: la dirección de este extremo en el túnel, su clave privada y, en el que espera, el puerto en el que escucha (`ListenPort`).
- `[Peer]`: el otro extremo. `PublicKey` es la clave pública del otro. `AllowedIPs` dice qué direcciones se mandan por el túnel a ese par y de cuáles se aceptan paquetes. `Endpoint` es la dirección real a la que se conecta; lo escribe solo el extremo que inicia.

Para no mostrar la clave privada, el comando la lee del archivo en una variable y la mete en la configuración. La clave pública del otro se la das con `PEER`. Escribirlo con `sh -c 'umask 077; ...'` deja el archivo con permiso `600`.

**En la VM Debian.** Cambiá lo que está entre comillas de `PEER` por la clave pública de la VM Rocky:

```bash
PRIV=$(sudo cat /etc/wireguard/privada.key)
PEER='pegá_acá_la_clave_pública_de_la_Rocky'
sudo sh -c 'umask 077; cat > /etc/wireguard/wg0.conf' <<EOF
[Interface]
Address = 10.8.0.1/24
ListenPort = 51820
PrivateKey = $PRIV

[Peer]
PublicKey = $PEER
AllowedIPs = 10.8.0.2/32
EOF
```

La VM Debian acepta del par solamente la dirección `10.8.0.2/32`, que es la de la VM Rocky.

**En la VM Rocky.** Cambiá `PEER` por la clave pública de la VM Debian:

```bash
PRIV=$(sudo cat /etc/wireguard/privada.key)
PEER='pegá_acá_la_clave_pública_de_la_Debian'
sudo sh -c 'umask 077; cat > /etc/wireguard/wg0.conf' <<EOF
[Interface]
Address = 10.8.0.2/24
PrivateKey = $PRIV

[Peer]
PublicKey = $PEER
Endpoint = 192.168.50.10:51820
AllowedIPs = 10.8.0.0/24
EOF
```

La VM Rocky manda por el túnel todo lo que vaya a `10.8.0.0/24`, y se conecta a la VM Debian por la red interna, al puerto 51820.

Comprobamos el archivo en cada VM, sin mostrar la clave privada:

```bash
sudo ls -l /etc/wireguard/wg0.conf
sudo grep -v PrivateKey /etc/wireguard/wg0.conf
```

En la VM Debian:

```text
-rw------- 1 root root 201 nov 29 23:52 /etc/wireguard/wg0.conf
[Interface]
Address = 10.8.0.1/24
ListenPort = 51820

[Peer]
PublicKey = saHlRVinxbpY8VJm6GXaWjzsKj/k7JW6Vv0O5Jan3Do=
AllowedIPs = 10.8.0.2/32
```

En la VM Rocky:

```text
-rw-------. 1 root root 213 nov 29 23:52 /etc/wireguard/wg0.conf
[Interface]
Address = 10.8.0.2/24

[Peer]
PublicKey = sVPObdCB+fRz5DyXhv0fCZfTuatHj82ddJ21W3NwuF0=
Endpoint = 192.168.50.10:51820
AllowedIPs = 10.8.0.0/24
```

Controlá que la clave de `PublicKey` en cada VM sea la pública **del otro** y no la propia. Es el error más común: si mezclás las claves, el túnel sube y no pasa tráfico.

## 4. Firewall en la VM Debian

La VM Debian va a tener un puerto abierto de más: el 51820/udp de WireGuard. Antes de abrirlo ponemos un firewall que descarte todo lo demás, como en el [Laboratorio 21.1](../lab21/lab21.1.md). Si ya lo tenés activo, los comandos de este paso se pueden repetir sin problema.

**En la VM Debian.** Instalamos ufw si falta y definimos la regla por default. Dejamos entrar SSH **antes** de activar el firewall:

```bash
sudo apt install -y ufw
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow ssh
sudo ufw show added
```

```text
Installing:
  ufw
...
Default incoming policy changed to 'deny'
(be sure to update your rules accordingly)
Default outgoing policy changed to 'allow'
(be sure to update your rules accordingly)
Rules updated
Rules updated (v6)
Added user rules (see 'ufw status' for running firewall):
ufw allow 22/tcp
```

Si ufw ya estaba instalado, `apt` avisa que ya está en la última versión y sigue.

> [!WARNING]
> `allow ssh` tiene que estar cargado antes de `enable`. Si activás el firewall sin esa regla, perdés la conexión SSH. Si pasara, entrá por la consola de la VM en VirtualBox y corré `sudo ufw disable`.

Activamos el firewall. Pide confirmación: escribí `y`.

```bash
sudo ufw enable
sudo ufw status verbose
```

```text
Command may disrupt existing ssh connections. Proceed with operation (y|n)? y
Firewall is active and enabled on system startup
Status: active
Logging: on (low)
Default: deny (incoming), allow (outgoing), disabled (routed)
New profiles: skip

To                         Action      From
--                         ------      ----
22/tcp                     ALLOW IN    Anywhere
22/tcp (v6)                ALLOW IN    Anywhere (v6)
```

Todavía no abrimos el 51820. Lo hacemos en el paso siguiente, después de ver qué pasa sin esa regla.

## 5. Levantar el túnel

`wg-quick up wg0` lee `/etc/wireguard/wg0.conf`, crea la interfaz, le pone la dirección y carga las claves. Se corre en las dos VM.

**En la VM Debian:**

```bash
sudo wg-quick up wg0
```

```text
[#] ip link add wg0 type wireguard
[#] wg setconf wg0 /dev/fd/63
[#] ip -4 address add 10.8.0.1/24 dev wg0
[#] ip link set mtu 1420 up dev wg0
```

**En la VM Rocky.** Levantamos el túnel e intentamos un `ping` a la dirección de la VM Debian en el túnel:

```bash
sudo wg-quick up wg0
ping -c 3 -W 2 10.8.0.1
```

```text
[#] ip link add wg0 type wireguard
[#] wg setconf wg0 /dev/fd/63
[#] ip -4 address add 10.8.0.2/24 dev wg0
[#] ip link set mtu 1420 up dev wg0
PING 10.8.0.1 (10.8.0.1) 56(84) bytes of data.

--- 10.8.0.1 ping statistics ---
3 packets transmitted, 0 received, 100% packet loss, time 2043ms
```

El túnel está arriba y el `ping` no pasa. Esto pasa porque el firewall de la VM Debian descarta los paquetes UDP al 51820. Lo vemos con `wg show` en la VM Rocky:

```bash
sudo wg show
```

```text
interface: wg0
  public key: saHlRVinxbpY8VJm6GXaWjzsKj/k7JW6Vv0O5Jan3Do=
  private key: (hidden)
  listening port: 43668

peer: sVPObdCB+fRz5DyXhv0fCZfTuatHj82ddJ21W3NwuF0=
  endpoint: 192.168.50.10:51820
  allowed ips: 10.8.0.0/24
  transfer: 0 B received, 148 B sent
```

La VM Rocky mandó 148 bytes (el intento de conexión) y no recibió nada. No hay línea `latest handshake`: los dos extremos nunca se saludaron. `private key: (hidden)` es normal: `wg` nunca muestra la clave privada.

El firewall deja constancia de lo que descarta. **En la VM Debian**, buscamos en el journal del kernel los paquetes bloqueados al puerto 51820:

```bash
sudo journalctl -k --no-pager | grep "UFW BLOCK" | grep "DPT=51820" | tail -n 2
```

```text
nov 29 23:52:38 lab2-vm kernel: [UFW BLOCK] IN=enp0s8 OUT= MAC=08:00:27:87:01:11:08:00:27:9f:c6:35:08:00 SRC=192.168.50.20 DST=192.168.50.10 LEN=176 TOS=0x08 PREC=0x80 TTL=64 ID=40701 PROTO=UDP SPT=43668 DPT=51820 LEN=156
```

Salida recortada: la línea larga es una sola. `[UFW BLOCK]` dice que ufw descartó el paquete, `SRC` es la VM Rocky, `PROTO=UDP` y `DPT=51820` el puerto de destino. Es la prueba: el firewall bloquea a WireGuard. Abrimos el puerto:

**En la VM Debian:**

```bash
sudo ufw allow 51820/udp
sudo ufw status numbered
```

```text
Rule added
Rule added (v6)
Status: active

     To                         Action      From
     --                         ------      ----
[ 1] 22/tcp                     ALLOW IN    Anywhere
[ 2] 51820/udp                  ALLOW IN    Anywhere
[ 3] 22/tcp (v6)                ALLOW IN    Anywhere (v6)
[ 4] 51820/udp (v6)             ALLOW IN    Anywhere (v6)
```

**En la VM Rocky.** Probamos de nuevo:

```bash
ping -c 3 -W 2 10.8.0.1
sudo wg show
```

```text
PING 10.8.0.1 (10.8.0.1) 56(84) bytes of data.
64 bytes from 10.8.0.1: icmp_seq=1 ttl=64 time=1831 ms
64 bytes from 10.8.0.1: icmp_seq=2 ttl=64 time=828 ms
64 bytes from 10.8.0.1: icmp_seq=3 ttl=64 time=2.83 ms

--- 10.8.0.1 ping statistics ---
3 packets transmitted, 3 received, 0% packet loss, time 2004ms
rtt min/avg/max/mdev = 2.830/887.047/1830.604/747.364 ms, pipe 2
interface: wg0
  public key: saHlRVinxbpY8VJm6GXaWjzsKj/k7JW6Vv0O5Jan3Do=
  private key: (hidden)
  listening port: 43668

peer: sVPObdCB+fRz5DyXhv0fCZfTuatHj82ddJ21W3NwuF0=
  endpoint: 192.168.50.10:51820
  allowed ips: 10.8.0.0/24
  latest handshake: Now
  transfer: 860 B received, 1.18 KiB sent
```

Los primeros paquetes tardan (acá 1831 ms y 828 ms) y pueden perderse: en ese tiempo los extremos negocian el túnel. Si el primer `ping` falla, repetilo unos segundos después. Cuando anda, `latest handshake` muestra cuándo fue el último saludo y `transfer` cuenta bytes en las dos direcciones.

**En la VM Debian**, el mismo `wg show` ahora conoce el `endpoint` de la VM Rocky, que aprendió de su primer paquete:

```bash
sudo wg show
```

```text
interface: wg0
  public key: sVPObdCB+fRz5DyXhv0fCZfTuatHj82ddJ21W3NwuF0=
  private key: (hidden)
  listening port: 51820

peer: saHlRVinxbpY8VJm6GXaWjzsKj/k7JW6Vv0O5Jan3Do=
  endpoint: 192.168.50.20:43668
  allowed ips: 10.8.0.2/32
  latest handshake: Now
  transfer: 916 B received, 860 B sent
```

Los dos extremos tienen `latest handshake`: el túnel funciona.

## 6. Un servidor web solo por el túnel

Una VPN permite ofrecer un servicio sin publicarlo en la red. Instalamos nginx en la VM Debian y abrimos el puerto 80 únicamente para lo que llega por `wg0`.

**En la VM Debian.** Si nginx ya estaba, `apt` lo deja como está:

```bash
sudo apt install -y nginx
sudo ss -tlnp | grep ":80 "
```

```text
Installing:
  nginx

Installing dependencies:
  nginx-common

Summary:
  Upgrading: 0, Installing: 2, Removing: 0, Not Upgrading: 44
  Download size: 726 kB
  Space needed: 1.906 kB / 16,6 GB available
...
LISTEN 0      511          0.0.0.0:80        0.0.0.0:*    users:(("nginx",pid=2005,fd=5),("nginx",pid=2003,fd=5))
LISTEN 0      511             [::]:80           [::]:*    users:(("nginx",pid=2005,fd=6),("nginx",pid=2003,fd=6))
```

nginx escucha en `0.0.0.0:80`, o sea en todas las interfaces. Lo que decide quién llega es el firewall. Probamos desde la VM Rocky con `curl`, a la dirección de la red interna y a la del túnel. `-m 5` espera cinco segundos como máximo y `%{http_code}` imprime el código HTTP (`000` quiere decir que no hubo respuesta):

**En la VM Rocky:**

```bash
curl -s -m 5 -o /dev/null -w "192.168.50.10: %{http_code}\n" http://192.168.50.10
curl -s -m 5 -o /dev/null -w "10.8.0.1: %{http_code}\n" http://10.8.0.1
```

```text
192.168.50.10: 000
10.8.0.1: 000
```

Las dos fallan: ufw descarta el puerto 80 en todas las interfaces. Si tu VM Debian venía del Laboratorio 21.1, vas a ver `200` en la primera: ese laboratorio dejó una regla `allow 80/tcp` que abre el 80 a todos. La sacamos más abajo.

**En la VM Debian.** Miramos si hay una regla general para el 80:

```bash
sudo ufw status numbered | grep -E " 80/tcp"
```

Si no imprime nada, seguí. Si imprime líneas del tipo `80/tcp ALLOW IN Anywhere`, borrá esa regla (y su par IPv6, que se borra sola):

```bash
sudo ufw delete allow 80/tcp
```

```text
Rule deleted
Rule deleted (v6)
```

Ahora abrimos el 80 solo para lo que entra por la interfaz `wg0`:

```bash
sudo ufw allow in on wg0 to any port 80 proto tcp
sudo ufw status numbered
```

```text
Rule added
Rule added (v6)
Status: active

     To                         Action      From
     --                         ------      ----
[ 1] 22/tcp                     ALLOW IN    Anywhere
[ 2] 51820/udp                  ALLOW IN    Anywhere
[ 3] 80/tcp on wg0              ALLOW IN    Anywhere
[ 4] 22/tcp (v6)                ALLOW IN    Anywhere (v6)
[ 5] 51820/udp (v6)             ALLOW IN    Anywhere (v6)
[ 6] 80/tcp (v6) on wg0         ALLOW IN    Anywhere (v6)
```

La regla dice `80/tcp on wg0`: el puerto 80 solo se abre para los paquetes que llegan por `wg0`. Si tenías otras reglas (por ejemplo `reject 8080/tcp` del 21.1), pueden seguir en la lista; no molestan.

**En la VM Rocky.** Repetimos las dos pruebas:

```bash
curl -s -m 5 -o /dev/null -w "192.168.50.10: %{http_code}\n" http://192.168.50.10
curl -s -m 5 -o /dev/null -w "10.8.0.1: %{http_code}\n" http://10.8.0.1
```

```text
192.168.50.10: 000
10.8.0.1: 200
```

Por la red interna no llega. Por el túnel sí: `200` es la página de bienvenida de nginx. El servicio existe en una sola dirección, la del túnel, y solo la VM que tiene la clave puede usarla.

## 7. Que el túnel arranque solo

Hasta ahora el túnel se levantó a mano con `wg-quick up`. Si se reinicia la VM, desaparece. `wg-quick@wg0` es la unidad de systemd que hace lo mismo con el archivo `wg0.conf`: la habilitamos para que arranque con el sistema. Primero bajamos el que está manual, porque no se pueden levantar los dos a la vez.

**En la VM Debian y en la VM Rocky**, el mismo comando:

```bash
sudo wg-quick down wg0
sudo systemctl enable --now wg-quick@wg0
systemctl is-enabled wg-quick@wg0
systemctl is-active wg-quick@wg0
ip -br a show wg0
```

En la VM Debian:

```text
[#] ip link delete dev wg0
Created symlink '/etc/systemd/system/multi-user.target.wants/wg-quick@wg0.service' → '/usr/lib/systemd/system/wg-quick@.service'.
enabled
active
wg0              UNKNOWN        10.8.0.1/24
```

En la VM Rocky el `Created symlink` se ve con otras comillas y `wg0` muestra `10.8.0.2/24`. `enabled` y `active` quieren decir que arranca con el sistema y que ya está andando. Comprobamos que el túnel sigue funcionando, **en la VM Rocky**:

```bash
ping -c 3 -W 2 10.8.0.1
```

```text
PING 10.8.0.1 (10.8.0.1) 56(84) bytes of data.
64 bytes from 10.8.0.1: icmp_seq=1 ttl=64 time=1.83 ms
64 bytes from 10.8.0.1: icmp_seq=2 ttl=64 time=1.91 ms
64 bytes from 10.8.0.1: icmp_seq=3 ttl=64 time=1.99 ms

--- 10.8.0.1 ping statistics ---
3 packets transmitted, 3 received, 0% packet loss, time 2003ms
rtt min/avg/max/mdev = 1.829/1.911/1.992/0.066 ms
```

Reiniciamos las dos VM. La sesión SSH se corta: esperá un minuto y volvé a entrar a cada una.

```bash
sudo reboot
```

Después del reinicio, **en la VM Debian**:

```bash
ip -br -4 a show enp0s8
ip -br a show wg0
sudo ufw status | head -n 2
systemctl is-active nginx
```

```text
enp0s8           UP             192.168.50.10/24
wg0              UNKNOWN        10.8.0.1/24
Status: active

active
```

La dirección de `enp0s8` volvió porque está en `/etc/network/interfaces.d/redcurso`, el firewall sigue activo y `wg0` tiene su dirección. **En la VM Rocky**, comprobamos el túnel y el servidor web:

```bash
ping -c 5 -W 2 10.8.0.1
curl -s -m 5 -o /dev/null -w "10.8.0.1: %{http_code}\n" http://10.8.0.1
curl -s -m 5 -o /dev/null -w "192.168.50.10: %{http_code}\n" http://192.168.50.10
sudo wg show | grep -E "peer|handshake|transfer"
```

```text
PING 10.8.0.1 (10.8.0.1) 56(84) bytes of data.
64 bytes from 10.8.0.1: icmp_seq=1 ttl=64 time=2.20 ms
...
--- 10.8.0.1 ping statistics ---
5 packets transmitted, 5 received, 0% packet loss, time 4008ms
rtt min/avg/max/mdev = 2.196/2.421/2.778/0.196 ms
10.8.0.1: 200
192.168.50.10: 000
peer: sVPObdCB+fRz5DyXhv0fCZfTuatHj82ddJ21W3NwuF0=
  latest handshake: 8 seconds ago
  transfer: 1.39 KiB received, 1.92 KiB sent
```

El `ping` tiene una salida recortada. Si el primero falla, o tarda, esperá unos segundos y probá de nuevo: después de un arranque los extremos tienen que volver a saludarse. Todo quedó como antes del reinicio sin tocar nada.

> [!NOTE]
> No deshagas nada: dejá el túnel, el firewall y nginx como están. Si querés bajar el túnel, en cada VM corré `sudo systemctl disable --now wg-quick@wg0`: lo detiene y lo saca del arranque. La interfaz `wg0` desaparece y la regla del puerto 51820 queda en ufw, sin nadie que escuche.

## Resumen del laboratorio

- WireGuard crea una interfaz de red, `wg0`, con una red privada propia (`10.8.0.0/24`). El tráfico a esas direcciones viaja cifrado hasta el otro extremo.
- Cada extremo tiene una clave privada, que no sale de la VM, y una pública, que se copia al otro. `wg genkey | wg pubkey` las genera y `umask 077` deja la privada con permiso `600`.
- En `wg0.conf`, `AllowedIPs` dice qué direcciones van por el túnel y de cuáles se acepta tráfico. `Endpoint` y `ListenPort` indican dónde se conecta cada extremo.
- El firewall tiene que dejar pasar el 51820/udp. Sin esa regla, el túnel sube y no pasa nada: `wg show` no muestra `latest handshake` y `journalctl -k` muestra `[UFW BLOCK]`.
- `ufw allow in on wg0 to any port 80 proto tcp` publica un servicio solo por el túnel. Si había una regla general `allow 80/tcp`, se saca con `ufw delete allow 80/tcp`.
- `wg show` es la comprobación: `latest handshake` y los bytes de `transfer` confirman que hay tráfico.
- `systemctl enable --now wg-quick@wg0` levanta el túnel en cada arranque. La dirección de la red interna también tiene que ser persistente: en Debian, con `/etc/network/interfaces.d/redcurso`.

## Enlaces útiles y referencias

- Ayuda: `man wg`, `man wg-quick`, `man ufw`, `man curl`.
- Clase 23: [presentación](https://linux.idepba.com.ar/clase23.html).
- WireGuard: [Quick Start](https://www.wireguard.com/quickstart/).
- Anterior: [Laboratorio 22.1 - Hardening básico en Debian](lab22.1.md).
- Siguiente: [Laboratorio 22.3 - fail2ban en Debian (opcional)](lab22.3.md).

-----

<p align="center">
<img src="../img/logos.footer.gray.webp">
</p>
