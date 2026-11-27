# Laboratorio 21.1 - Firewall con ufw en Debian

## Objetivo

- Armar la red interna entre la VM Debian y la VM Rocky.
- Instalar un servidor web en la Debian y protegerla con ufw: regla por default restrictiva y solo SSH y web abiertos.
- Comprobar desde la Rocky con `nc` y `nmap` qué puerto conecta, cuál se descarta y cuál se rechaza.
- Dejar las dos VM como estaban.

### Punto de partida

- La VM Debian del curso, con la cuenta administradora (por ejemplo `cristian`) y el acceso por SSH del [Laboratorio 3](../lab3/lab3.md) (puerto 2222).
- La VM Rocky Linux, con la cuenta `usuario` (contraseña `linux410`) y acceso por SSH en el puerto 2223.

No hace falta haber hecho otros laboratorios, ni el 21.2: todo lo que se instala y se configura acá se crea en el laboratorio. Al terminar queda armado, porque el próximo laboratorio lo usa. La teoría está en la [clase 22](https://linux.idepba.com.ar/clase22.html).

> [!IMPORTANT]
> **¿No tenés la VM de Rocky?** Descargá `Lab_Rocky.ova` y `Lab_Rocky.ova.sha256` de [linux-files.idep.atepba.org.ar](https://linux-files.idep.atepba.org.ar/) y seguí los pasos 2 a 4 del [Laboratorio 10.2](../lab10/lab10.2.md): comprobar la descarga, importar la VM e iniciarla. Hacen falta unos 6 GB libres en la anfitriona. Si la VM Rocky ya tiene reglas de reenvío de otros laboratorios, no las toques.

> [!WARNING]
> Vas a activar un firewall en la Debian. Si lo activás sin permitir antes SSH, te quedás sin acceso por la red: el paso 3 va en orden para que no pase. Conviene tomar una instantánea de las dos VM antes de empezar. Si en tu Debian ya usás ufw o nginx, no hagas este laboratorio en esa VM: cambia su configuración.

> [!NOTE]
> Reemplazá `cristian` por tu usuario. Las fechas, los tiempos, los identificadores y los números de proceso de tus salidas van a ser otros. Las salidas de `apt` y `dnf` están recortadas: se muestra lo que se instala y se omite el progreso. En las de `nc` se omiten las líneas `Ncat: Version` y `Ncat: 0 bytes sent...` de cada corrida.

### Qué vamos a armar

La Debian es el servidor que vamos a proteger y la Rocky, el equipo que la mira desde afuera:

| VM | Papel | Placa | Dirección | Nombre |
| :--- | :--- | :--- | :--- | :--- |
| Debian | servidor con ufw | `enp0s8` (red `redcurso`) | `192.168.50.10/24` | `debian` |
| Rocky | mira desde afuera | `enp0s8` (red `redcurso`) | `192.168.50.20/24` | `rocky` |

Cada paso dice dónde se trabaja:

- **En la Debian.** Una terminal con `ssh -p 2222 cristian@localhost`. El prompt dice `cristian@lab2-vm`.
- **En la Rocky.** Una terminal con `ssh -p 2223 usuario@localhost`. El prompt dice `[usuario@localhost ~]$`.
- **En la anfitriona.** La terminal de tu equipo (PowerShell en Windows), solo para VirtualBox.

## 0. Preparación: la red interna

> [!TIP]
> **¿Hiciste el [Laboratorio 21.2](lab21.2.md) y dejaste la red armada?** No tenés que conectarla de nuevo: andá directo al [paso 1](#1-un-servicio-web-en-la-debian). La dirección de la Debian se pierde si reiniciaste la VM; si `ip -br -4 a show enp0s8` no muestra `192.168.50.10/24`, repetí antes los dos primeros comandos de «La dirección de cada VM».

La segunda placa se agrega igual que en el paso 1 del [Laboratorio 17](../lab17/lab17.md#1-la-red-interna). Si todavía tenés el Adaptador 2 en las dos VM, salteá la parte de VirtualBox y andá a «La dirección de cada VM».

### La segunda placa en VirtualBox

Con las dos VM **apagadas** (`sudo poweroff` desde cada una), hacé esto con cada VM. Con la Debian primero:

1. En VirtualBox, seleccioná la VM y abrí **Configuración**. Si ves el modo **Basic**, pasá a **Expert**.
2. Entrá en **Red** (1).
3. Elegí la pestaña **Adaptador 2** (2).
4. Tildá **Habilitar adaptador de red** (3).
5. En **Conectar a**, elegí **Red interna** (4).
6. En **Nombre**, escribí `redcurso` (5). Tiene que ser el mismo nombre en las dos VM.

![Configuración de red de Lab2: Adaptador 2 habilitado y conectado a la red interna redcurso](../img/lab16/virtualbox-adaptador2.png)

Aceptá y repetí lo mismo en la VM Rocky (`Lab_Rocky`). No toques el **Adaptador 1**: ahí están las reglas de reenvío de puertos.

Si preferís la línea de comandos, con las VM apagadas se hace en la anfitriona (cambiá `Lab2` y `Lab_Rocky` por los nombres de tus VM):

```bash
VBoxManage modifyvm Lab2 --nic2 intnet --intnet2 redcurso
VBoxManage modifyvm Lab_Rocky --nic2 intnet --intnet2 redcurso
```

Encendé las dos VM y entrá a cada una por SSH, en dos terminales de la anfitriona:

```bash
ssh -p 2222 cristian@localhost
```

```bash
ssh -p 2223 usuario@localhost
```

### La dirección de cada VM

**En la Debian.** Ponemos la dirección fija en `enp0s8` y levantamos la placa:

```bash
sudo ip addr add 192.168.50.10/24 dev enp0s8
sudo ip link set enp0s8 up
ip -br -4 a show enp0s8
```

```text
enp0s8           UP             192.168.50.10/24 
```

Si la primera vez dice `DOWN`, esperá un segundo y repetí el último comando.

> [!NOTE]
> Con `ip` la dirección se pierde al reiniciar la VM. Si reiniciás en medio del laboratorio, repetí los dos primeros comandos.

**En la Rocky.** La dirección va en una conexión de NetworkManager que llamamos `redcurso`:

```bash
sudo nmcli con add type ethernet ifname enp0s8 con-name redcurso ipv4.method manual ipv4.addresses 192.168.50.20/24 ipv6.method disabled
sudo nmcli con up redcurso
ip -br -4 a show enp0s8
```

```text
Conexión «redcurso» (3a824de4-cef9-42f9-ab5f-4559f3292626) añadida con éxito.
Conexión activada con éxito (ruta activa D-Bus: /org/freedesktop/NetworkManager/ActiveConnection/4)
enp0s8           UP             192.168.50.20/24 
```

### Los nombres `debian` y `rocky`

Para escribir `debian` y `rocky` en lugar de las direcciones, los agregamos a `/etc/hosts`, el archivo donde cada VM anota nombres a mano. Es lo mismo que hace un DNS, pero en un archivo local.

**En las dos.** Primero mirá que no estén ya:

```bash
grep "^192.168.50." /etc/hosts
```

Si no imprime nada, seguí. Si aparecen líneas de otro laboratorio, borralas con `sudo sed -i '/^192.168.50.[12]0 /d' /etc/hosts` y volvé a mirar. Después agregá las dos líneas, en las dos VM:

```bash
printf '192.168.50.10 debian\n192.168.50.20 rocky\n' | sudo tee -a /etc/hosts
```

```text
192.168.50.10 debian
192.168.50.20 rocky
```

`tee -a` muestra lo que agrega al final del archivo.

### Comprobar

**En la Debian:**

```bash
ping -c 2 rocky
```

```text
PING rocky (192.168.50.20) 56(84) bytes of data.
64 bytes from rocky (192.168.50.20): icmp_seq=1 ttl=64 time=0.561 ms
64 bytes from rocky (192.168.50.20): icmp_seq=2 ttl=64 time=1.24 ms

--- rocky ping statistics ---
2 packets transmitted, 2 received, 0% packet loss, time 1003ms
rtt min/avg/max/mdev = 0.561/0.901/1.241/0.340 ms
```

**En la Rocky:**

```bash
ping -c 2 debian
```

```text
PING debian (192.168.50.10) 56(84) bytes of data.
64 bytes from debian (192.168.50.10): icmp_seq=1 ttl=64 time=0.317 ms
64 bytes from debian (192.168.50.10): icmp_seq=2 ttl=64 time=1.02 ms

--- debian ping statistics ---
2 packets transmitted, 2 received, 0% packet loss, time 1004ms
rtt min/avg/max/mdev = 0.317/0.667/1.017/0.350 ms
```

Se ve el nombre entre paréntesis junto a la dirección: el `ping` usó `/etc/hosts`. Si no responde, revisá con `ip -br -4 a` que `enp0s8` tenga su dirección en las dos VM y que la red interna se llame `redcurso` en las dos.

## 1. Un servicio web en la Debian

Un firewall protege servicios, así que necesitamos uno. Instalamos nginx, un servidor web. Antes actualizamos la lista de paquetes: sin eso, `apt install` puede fallar con un error 404.

**En la Debian:**

```bash
sudo apt update
sudo apt install -y nginx
```

```text
Des:1 http://security.debian.org/debian-security trixie-security InRelease [43,4 kB]
Des:2 http://deb.debian.org/debian trixie InRelease [140 kB]
...
Descargados 27,7 MB en 2s (14,5 MB/s)
Se pueden actualizar 44 paquetes. Ejecute «apt list --upgradable» para verlos.
Installing:
  nginx

Installing dependencies:
  nginx-common

Summary:
  Upgrading: 0, Installing: 2, Removing: 0, Not Upgrading: 44
  Download size: 726 kB
  Space needed: 1.906 kB / 16,6 GB available
```

Son dos paquetes nuevos, `nginx` y `nginx-common`. En Debian el servicio arranca solo. Veamos qué puertos escucha la Debian:

```bash
sudo ss -tlnp
```

```text
State  Recv-Q Send-Q Local Address:Port Peer Address:PortProcess
LISTEN 0      511          0.0.0.0:80        0.0.0.0:*    users:(("nginx",pid=1200,fd=5),("nginx",pid=1199,fd=5))
LISTEN 0      128          0.0.0.0:22        0.0.0.0:*    users:(("sshd",pid=747,fd=6))
LISTEN 0      511             [::]:80           [::]:*    users:(("nginx",pid=1200,fd=6),("nginx",pid=1199,fd=6))
LISTEN 0      128             [::]:22           [::]:*    users:(("sshd",pid=747,fd=7))
```

`ss` mira desde adentro. Hay dos servicios escuchando en todas las direcciones: SSH en el 22 y nginx en el 80. Son las dos puertas que tiene la Debian.

## 2. Mirar desde la Rocky, sin firewall

Ahora miramos la Debian desde afuera. Instalamos `nmap` en la Rocky, que trae también `nc` (en la Rocky es `ncat`). `nc` prueba si un puerto contesta.

**En la Rocky:**

```bash
sudo dnf install -y nmap
```

```text
Instalando:
 nmap             x86_64       3:7.92-5.el9               appstream       5.4 M
Instalando dependencias:
 libibverbs       x86_64       61.0-3.el9                 baseos          463 k
 libpcap          x86_64       14:1.10.0-4.el9_9.2        baseos          171 k
 nmap-ncat        x86_64       3:7.92-5.el9               appstream       222 k

Resumen de la transacción
Instalar  4 Paquetes
...
¡Listo!
```

Probamos el 22 y el 80 de la Debian:

```bash
nc -vz -w 3 debian 22
nc -vz -w 3 debian 80
```

```text
Ncat: Connected to 192.168.50.10:22.
Ncat: Connected to 192.168.50.10:80.
```

`-z` solo prueba la conexión, `-v` muestra el resultado y `-w 3` espera como máximo tres segundos. `Connected` quiere decir que hay un servicio y nada lo frena. Es el punto de partida: la Debian no tiene firewall.

## 3. Instalar y activar ufw

**En la Debian.** Instalamos ufw y miramos su estado:

```bash
sudo apt install -y ufw
sudo ufw status
```

```text
Installing:
  ufw

Summary:
  Upgrading: 0, Installing: 1, Removing: 0, Not Upgrading: 44
  Download size: 169 kB
  Space needed: 880 kB / 16,6 GB available
...
Status: inactive
```

Instalarlo no lo activa: sigue `inactive`. Ahora definimos las reglas por default y dejamos entrar SSH:

```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow ssh
```

```text
Default incoming policy changed to 'deny'
(be sure to update your rules accordingly)
Default outgoing policy changed to 'allow'
(be sure to update your rules accordingly)
Rules updated
Rules updated (v6)
```

Todo lo que entra se descarta, salvo lo que permitamos, y lo que sale queda libre. La única regla que agregamos es SSH, que ufw traduce a `22/tcp`. Antes de activar, `ufw show added` lista lo que cargamos:

```bash
sudo ufw show added
```

```text
Added user rules (see 'ufw status' for running firewall):
ufw allow 22/tcp
```

> [!WARNING]
> `allow ssh` tiene que estar cargado antes de `enable`. Si activás el firewall sin esa regla, perdés la conexión SSH. Si pasara, entrá por la consola de la VM en VirtualBox y corré `sudo ufw disable`.

Activamos el firewall. ufw avisa que puede cortar SSH y pide confirmación: escribí `y`.

```bash
sudo ufw enable
```

```text
Command may disrupt existing ssh connections. Proceed with operation (y|n)? y
Firewall is active and enabled on system startup
```

```bash
sudo ufw status verbose
```

```text
Status: active
Logging: on (low)
Default: deny (incoming), allow (outgoing), disabled (routed)
New profiles: skip

To                         Action      From
--                         ------      ----
22/tcp                     ALLOW IN    Anywhere
22/tcp (v6)                ALLOW IN    Anywhere (v6)
```

`Default` es la regla por default. La lista dice que solo entra el 22, por IPv4 y por IPv6 (`v6`).

Antes de cerrar la terminal que tenés abierta, comprobá que se puede entrar de nuevo. Abrí una terminal nueva en la anfitriona y corré:

```bash
ssh -p 2222 cristian@localhost
```

Si entra, la regla de SSH funciona y ya podés cerrar la sesión vieja. La sesión que ya estaba abierta no sirve de prueba, porque sigue andando por una conexión que existía antes del firewall.

## 4. El 22 pasa y el 80 no

**En la Rocky:**

```bash
nc -vz -w 3 debian 22
nc -vz -w 3 debian 80
```

```text
Ncat: Connected to 192.168.50.10:22.
Ncat: TIMEOUT.
```

El 22 conecta, porque tiene regla. El 80 da `TIMEOUT`: nginx sigue andando en la Debian, pero el firewall descarta los paquetes y la Rocky se queda esperando hasta que se vence el tiempo de `-w 3`.

## 5. Abrir el 80

**En la Debian:**

```bash
sudo ufw allow 80/tcp
sudo ufw status numbered
```

```text
Rule added
Rule added (v6)
Status: active

     To                         Action      From
     --                         ------      ----
[ 1] 22/tcp                     ALLOW IN    Anywhere
[ 2] 80/tcp                     ALLOW IN    Anywhere
[ 3] 22/tcp (v6)                ALLOW IN    Anywhere (v6)
[ 4] 80/tcp (v6)                ALLOW IN    Anywhere (v6)
```

**En la Rocky:**

```bash
nc -vz -w 3 debian 80
```

```text
Ncat: Connected to 192.168.50.10:80.
```

Con la regla, el 80 conecta.

## 6. Descartar o rechazar

Cuando el firewall frena una conexión puede descartarla, sin contestar, o rechazarla, avisando que no. Probemos el rechazo con el 8080, donde no hay ningún servicio.

**En la Debian:**

```bash
sudo ufw reject 8080/tcp
```

```text
Rule added
Rule added (v6)
```

**En la Rocky.** El 8080 tiene `reject` y el 8081 no tiene ninguna regla:

```bash
nc -vz -w 3 debian 8080
nc -vz -w 3 debian 8081
```

```text
Ncat: Connection refused.
Ncat: TIMEOUT.
```

El 8080 falla al instante con `Connection refused`: el firewall contestó que no. El 8081 espera los tres segundos y da `TIMEOUT`: la regla por default lo descartó.

## 7. Ver todo junto con nmap

`nmap` prueba varios puertos de una vez y los clasifica. Con `sudo` y `--reason` también dice por qué.

**En la Rocky:**

```bash
sudo nmap --reason -p 22,80,8080,8081 debian
```

```text
Starting Nmap 7.92 ( https://nmap.org ) at 2026-11-26 23:46 -03
Nmap scan report for debian (192.168.50.10)
Host is up, received arp-response (0.00054s latency).

PORT     STATE    SERVICE         REASON
22/tcp   open     ssh             syn-ack ttl 64
80/tcp   open     http            syn-ack ttl 64
8080/tcp closed   http-proxy      reset ttl 64
8081/tcp filtered blackice-icecap no-response
MAC Address: 08:00:27:87:01:11 (Oracle VirtualBox virtual NIC)

Nmap done: 1 IP address (1 host up) scanned in 1.30 seconds
```

- `open`: hay un servicio y el firewall lo deja pasar (22 y 80).
- `closed`: el equipo contestó que no (`reset`). El 8080 está rechazado por el firewall, pero se ve igual que un puerto sin servicio.
- `filtered`: nadie contestó (`no-response`). El 8081 lo descartó el firewall: de afuera no se sabe si hay algo detrás.

> [!NOTE]
> No deshagas nada: dejá la red y lo que instalaste como están. El próximo laboratorio sigue desde acá.

## Resumen del laboratorio

- Un firewall de host decide qué conexiones entran. ufw lo maneja en Debian: `default deny incoming` pone la regla por default y `allow` abre lo necesario.
- `allow ssh` va antes de `enable`, y se prueba con una sesión SSH nueva antes de cerrar la vieja.
- `nc -vz -w 3 equipo puerto` prueba un puerto: `Connected` es que pasa, `Connection refused` es un rechazo inmediato y `TIMEOUT` es que alguien descartó el paquete.
- `ufw reject` rechaza y la regla por default descarta. `nmap --reason` lo muestra como `closed` (`reset`) y `filtered` (`no-response`).
- `ufw status numbered` lista las reglas, con la versión IPv4 y la IPv6 de cada una.

## Enlaces útiles y referencias

- Ayuda: `man ufw`, `man nc`, `man nmap`, `man ss`.
- Clase 22: [presentación](https://linux.idepba.com.ar/clase22.html).
- Anterior: [Laboratorio 20.2 - Samba](../lab20/lab20.2.md).
- Siguiente: [Laboratorio 21.2 - Firewall con firewalld en Rocky Linux](lab21.2.md).

-----

<p align="center">
<img src="../img/logos.footer.gray.webp">
</p>
