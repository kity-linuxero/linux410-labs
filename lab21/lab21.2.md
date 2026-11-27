# Laboratorio 21.2 - Firewall con firewalld en Rocky Linux

## Objetivo

- Armar la red interna entre la VM Debian y la VM Rocky.
- Ver el firewall que la Rocky trae de fábrica y comprobar desde la Debian qué deja pasar.
- Abrir el servicio `http` y ver la diferencia entre la regla en ejecución y la permanente.
- Dejar las dos VM como estaban.

### Punto de partida

- La VM Debian del curso, con la cuenta administradora (por ejemplo `cristian`) y el acceso por SSH del [Laboratorio 3](../lab3/lab3.md) (puerto 2222).
- La VM Rocky Linux, con la cuenta `usuario` (contraseña `linux410`) y acceso por SSH en el puerto 2223.

No hace falta haber hecho otros laboratorios, ni el 21.1: todo lo que se instala y se configura acá se crea en el laboratorio. Al terminar queda armado, porque el próximo laboratorio lo usa. La teoría está en la [clase 22](https://linux.idepba.com.ar/clase22.html).

> [!IMPORTANT]
> **¿No tenés la VM de Rocky?** Descargá `Lab_Rocky.ova` y `Lab_Rocky.ova.sha256` de [linux-files.idep.atepba.org.ar](https://linux-files.idep.atepba.org.ar/) y seguí los pasos 2 a 4 del [Laboratorio 10.2](../lab10/lab10.2.md): comprobar la descarga, importar la VM e iniciarla. Hacen falta unos 6 GB libres en la anfitriona. Si la VM Rocky ya tiene reglas de reenvío de otros laboratorios, no las toques.

> [!WARNING]
> Vas a cambiar el firewall de la Rocky. Conviene tomar una instantánea de las dos VM antes de empezar. Si en tu Rocky ya usás nginx o abriste el servicio `http`, no hagas este laboratorio en esa VM.

> [!NOTE]
> Reemplazá `cristian` por tu usuario. Las fechas, los tiempos, los identificadores y los números de proceso de tus salidas van a ser otros. Las salidas de `dnf` están recortadas: se muestra lo que se instala y se omite el progreso. En esta guía `firewall-cmd` va siempre con `sudo`.

### Qué vamos a armar

La Rocky es el servidor que vamos a proteger y la Debian, el equipo que la mira desde afuera. La Debian ya trae `nc`, así que no instalamos nada en ella:

| VM | Papel | Placa | Dirección | Nombre |
| :--- | :--- | :--- | :--- | :--- |
| Debian | mira desde afuera | `enp0s8` (red `redcurso`) | `192.168.50.10/24` | `debian` |
| Rocky | servidor con firewalld | `enp0s8` (red `redcurso`) | `192.168.50.20/24` | `rocky` |

Cada paso dice dónde se trabaja:

- **En la Debian.** Una terminal con `ssh -p 2222 cristian@localhost`. El prompt dice `cristian@lab2-vm`.
- **En la Rocky.** Una terminal con `ssh -p 2223 usuario@localhost`. El prompt dice `[usuario@localhost ~]$`.
- **En la anfitriona.** La terminal de tu equipo (PowerShell en Windows), solo para VirtualBox.

## 0. Preparación: la red interna

> [!TIP]
> **¿Hiciste el [Laboratorio 21.1](lab21.1.md) y dejaste la red armada?** No tenés que conectarla de nuevo: andá directo al [paso 1](#1-el-firewall-de-fábrica). La dirección de la Debian se pierde si reiniciaste la VM; si `ip -br -4 a show enp0s8` no muestra `192.168.50.10/24`, repetí antes los dos primeros comandos de «La dirección de cada VM».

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
## 1. El firewall de fábrica

firewalld agrupa las reglas en zonas. Cada placa de red pertenece a una zona, y cada zona permite ciertos servicios. Veamos cómo viene la Rocky.

**En la Rocky:**

```bash
sudo firewall-cmd --state
sudo firewall-cmd --get-active-zones
sudo firewall-cmd --list-all
```

```text
running
public
  interfaces: enp0s3 enp0s8
public (active)
  target: default
  icmp-block-inversion: no
  interfaces: enp0s3 enp0s8
  sources: 
  services: cockpit dhcpv6-client ssh
  ports: 
  protocols: 
  forward: yes
  masquerade: no
  forward-ports: 
  source-ports: 
  icmp-blocks: 
  rich rules: 
```

El firewall está corriendo y las dos placas están en la zona `public`. Esa zona deja pasar tres servicios: `ssh`, `cockpit` y `dhcpv6-client`. Todo lo demás se rechaza.

## 2. Un servicio web que no se ve

Instalamos nginx en la Rocky y lo arrancamos.

**En la Rocky:**

```bash
sudo dnf install -y nginx
sudo systemctl start nginx
sudo ss -tlnp | grep :80
```

```text
Instalando:
 nginx               x86_64   2:1.20.1-32.el9_9.2.rocky.0.1   appstream    39 k
Instalando dependencias:
 nginx-core          x86_64   2:1.20.1-32.el9_9.2.rocky.0.1   appstream   572 k
 nginx-filesystem    noarch   2:1.20.1-32.el9_9.2.rocky.0.1   appstream    12 k
 rocky-logos-httpd   noarch   90.17-1.el9                     appstream    24 k

Resumen de la transacción
Instalar  4 Paquetes
...
¡Listo!
LISTEN 0      511          0.0.0.0:80        0.0.0.0:*    users:(("nginx",pid=2440,fd=6),("nginx",pid=2436,fd=6))
LISTEN 0      511             [::]:80           [::]:*    users:(("nginx",pid=2440,fd=7),("nginx",pid=2436,fd=7))
```

nginx escucha en el 80. Ahora probamos desde la Debian el 22 y el 80 de la Rocky. `nc` prueba si un puerto contesta: `-z` solo prueba la conexión, `-v` muestra el resultado y `-w 3` espera como máximo tres segundos.

**En la Debian:**

```bash
nc -vz -w 3 rocky 22
nc -vz -w 3 rocky 80
```

```text
rocky [192.168.50.20] 22 (ssh) open
rocky [192.168.50.20] 80 (http) : No route to host
```

El 22 conecta porque la zona `public` permite `ssh`. El 80 da `No route to host`: nginx está escuchando, pero firewalld rechaza la conexión y la Debian recibe el aviso.

## 3. Abrir el servicio http

**En la Rocky.** Agregamos el servicio `http` (el puerto `80/tcp`) y miramos la lista:

```bash
sudo firewall-cmd --add-service=http
sudo firewall-cmd --list-services
```

```text
success
cockpit dhcpv6-client http ssh
```

**En la Debian:**

```bash
nc -vz -w 3 rocky 80
```

```text
rocky [192.168.50.20] 80 (http) open
```

Ahora el 80 conecta. Esta regla está solo en ejecución: sin `--permanent`, firewalld la usa ahora y no la guarda.

## 4. Recargar el firewall

`--reload` vuelve a leer la configuración guardada.

**En la Rocky:**

```bash
sudo firewall-cmd --reload
sudo firewall-cmd --list-services
```

```text
success
cockpit dhcpv6-client ssh
```

**En la Debian:**

```bash
nc -vz -w 3 rocky 80
```

```text
rocky [192.168.50.20] 80 (http) : No route to host
```

`http` desapareció. La regla en ejecución se perdió porque nunca se guardó. Lo mismo pasaría si se reinicia la Rocky.

## 5. Hacerlo permanente

**En la Rocky.** Con `--permanent` la regla se guarda, pero todavía no filtra: hay que recargar. Vemos la lista en ejecución antes y después de `--reload`, y la permanente al final:

```bash
sudo firewall-cmd --permanent --add-service=http
sudo firewall-cmd --list-services
sudo firewall-cmd --reload
sudo firewall-cmd --list-services
sudo firewall-cmd --permanent --list-services
```

```text
success
cockpit dhcpv6-client ssh
success
cockpit dhcpv6-client http ssh
cockpit dhcpv6-client http ssh
```

Las cinco líneas, en orden: el `--permanent` guardó la regla (`success`); la lista en ejecución todavía no tiene `http`; el `--reload` la carga (`success`); ahora la lista en ejecución sí tiene `http`; y la lista permanente también.

**En la Debian:**

```bash
nc -vz -w 3 rocky 80
```

```text
rocky [192.168.50.20] 80 (http) open
```

Ahora el 80 conecta y la regla sobrevive a los reinicios.

> [!NOTE]
> No deshagas nada: dejá la red y lo que instalaste como están. El próximo laboratorio sigue desde acá.

## Resumen del laboratorio

- firewalld agrupa las reglas en zonas. La zona `public` de fábrica permite `ssh`, `cockpit` y `dhcpv6-client`, y rechaza el resto: desde afuera, `nc` da `No route to host`.
- `firewall-cmd --add-service=http` abre el servicio solo en ejecución. `--reload` lo pierde, y también un reinicio.
- `--permanent` guarda la regla pero no cambia lo que filtra ahora: hace falta `--reload`.
- `--list-services` muestra lo que filtra ahora y `--permanent --list-services`, lo que queda guardado.
- Un servicio puede estar andando y no verse desde afuera: nginx escuchaba en el 80 y la Debian no podía entrar hasta que se abrió `http`.

## Enlaces útiles y referencias

- Ayuda: `man firewall-cmd`, `man firewalld`, `man nc`.
- Clase 22: [presentación](https://linux.idepba.com.ar/clase22.html).
- Anterior: [Laboratorio 21.1 - Firewall con ufw en Debian](lab21.1.md).

-----

<p align="center">
<img src="../img/logos.footer.gray.webp">
</p>
