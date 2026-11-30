# Laboratorio 22.1 - Hardening básico en Debian

## Objetivo

- Recorrer en la VM Debian la lista de revisión de la clase de hardening y anotar lo que se encuentra.
- Apagar un servicio que no se usa y comprobar que se apagó.
- Mirar cómo está configurado sshd, qué cuentas tienen shell y si hay un firewall activo.
- Practicar la mitigación de Copy Fail bloqueando el módulo `algif_aead`.

### Punto de partida

- La VM Debian del curso, con la cuenta administradora (por ejemplo `cristian`) y el acceso por SSH del [Laboratorio 3](../lab3/lab3.md) (puerto 2222).

No hace falta la VM Rocky ni haber hecho otros laboratorios: todo se mira y se cambia en la VM Debian. Los pasos andan tanto en una VM Debian de fábrica como en una que ya tiene ufw, nginx u otros servicios de laboratorios anteriores. La teoría está en la [clase 23](https://linux.idepba.com.ar/clase23.html).

> [!WARNING]
> Este laboratorio apaga un servicio y agrega un archivo de configuración de módulos del kernel. Son cambios chicos y se deshacen con un comando, que se indica en cada paso. Conviene tomar una instantánea de la VM antes de empezar.

> [!NOTE]
> Reemplazá `cristian` por tu usuario. Las fechas, los números de proceso y las cuentas de tus salidas van a ser otros: en tu VM puede haber más o menos servicios y usuarios. Las salidas largas están recortadas y se marca con `...`.

### Qué vamos a armar

Hardening es una revisión que se repite, y la lista de la clase tiene una pregunta por cada cosa que se mira. En este laboratorio vas a completar una tabla como esta, con lo que encuentres en tu VM Debian:

| Paso | Qué se mira | Qué encontré |
| :--- | :--- | :--- |
| 1 | Puertos que escuchan | |
| 2 | Servicios que arrancan solos | |
| 3 | Servicio que se puede apagar | |
| 4 | Configuración de sshd | |
| 5 | Cuentas con shell y quién es administrador | |
| 6 | Firewall | |
| 7 | Intentos fallidos de SSH | |
| 8 | Módulo `algif_aead` | |

Todos los pasos se hacen **en la VM Debian**, en una terminal con `ssh -p 2222 cristian@localhost`. El prompt dice `cristian@lab2-vm`.

## 1. Qué escucha

Cada servicio que escucha en un puerto es una puerta de entrada. Lo primero es saber cuáles hay. `ss` lista los sockets: `-t` es TCP, `-u` UDP, `-l` los que escuchan, `-p` el proceso y `-n` muestra números en lugar de nombres.

```bash
sudo ss -tulpn
```

```text
Netid State  Recv-Q Send-Q                          Local Address:Port Peer Address:PortProcess
udp   UNCONN 0      0                                   10.0.2.15:68        0.0.0.0:*    users:(("dhcpcd",pid=859,fd=3))
udp   UNCONN 0      0           [fe80::364:3345:a464:8e46]%enp0s3:546          [::]:*    users:(("dhcpcd",pid=791,fd=3))
tcp   LISTEN 0      128                                   0.0.0.0:22        0.0.0.0:*    users:(("sshd",pid=745,fd=6))
tcp   LISTEN 0      128                                      [::]:22           [::]:*    users:(("sshd",pid=745,fd=7))
```

Salida recortada: se sacó una línea UDP de IPv6. Para cada línea mirá la dirección local y el proceso. `0.0.0.0:22` quiere decir que sshd acepta conexiones por cualquier interfaz. Una dirección `127.0.0.1` escucha solo desde la propia VM. Los `dhcpcd` en el puerto 68 y 546 son el cliente DHCP, que pide la dirección de red: no recibe conexiones de afuera.

En la VM Debian de fábrica, la única puerta abierta es SSH. Anotá en la tabla lo que escucha en la tuya. Si ves otros puertos, por ejemplo el 80 de nginx, anotalos también.

## 2. Qué arranca solo

Un servicio puede no estar escuchando y aun así arrancar con cada inicio. Se miran los dos estados: los **habilitados** (arrancan con el sistema) y los que están **en ejecución** ahora.

```bash
systemctl list-unit-files --type=service --state=enabled --no-pager
```

```text
UNIT FILE                  STATE   PRESET
anacron.service            enabled enabled
apparmor.service           enabled enabled
bluetooth.service          enabled enabled
console-setup.service      enabled enabled
cron.service               enabled enabled
...
ssh.service                enabled enabled
sshd-keygen.service        enabled enabled
systemd-pstore.service     enabled enabled
systemd-timesyncd.service  enabled enabled
wpa_supplicant.service     enabled enabled
wtmpdb-update-boot.service enabled enabled

16 unit files listed.
```

```bash
systemctl list-units --type=service --state=running --no-pager
```

```text
  UNIT                      LOAD   ACTIVE SUB     DESCRIPTION
  cron.service              loaded active running Regular background program processing daemon
  dbus.service              loaded active running D-Bus System Message Bus
  getty@tty1.service        loaded active running Getty on tty1
  ssh.service               loaded active running OpenBSD Secure Shell server
  ...
  user@1000.service         loaded active running User Manager for UID 1000
  wpa_supplicant.service    loaded active running WPA supplicant

10 loaded units listed.
```

Las dos listas están recortadas con `...`. La primera dice qué arranca solo y la segunda qué está corriendo ahora. No siempre coinciden: `bluetooth.service` está habilitado pero no corre, porque la VM no tiene placa bluetooth. Para cada servicio que no reconozcas, `systemctl status nombre` y `man` te dicen para qué sirve. Anotá cuántos servicios habilitados y cuántos en ejecución tenés.

## 3. Apagar lo que no se usa

Lo que no se usa se apaga: menos servicios corriendo, menos para vigilar y para actualizar. Un candidato en esta VM es `wpa_supplicant`, el servicio que maneja el wifi. La VM no tiene placa wifi, así que no hace nada útil.

Primero comprobamos que existe y que la VM no tiene placa inalámbrica:

```bash
systemctl is-enabled wpa_supplicant
systemctl is-active wpa_supplicant
ip -br link
```

```text
enabled
active
lo               UNKNOWN        00:00:00:00:00:00 <LOOPBACK,UP,LOWER_UP>
enp0s3           UP             08:00:27:c6:71:ba <BROADCAST,MULTICAST,UP,LOWER_UP>
```

No aparece ninguna interfaz `wl...`, que es como se llaman las placas wifi. Si en tu VM `is-enabled` contesta `not-found`, el servicio no está instalado: no hay nada que apagar, anotalo en la tabla y pasá al paso 4.

Apagamos el servicio. `disable` saca el arranque automático y `--now` además lo detiene ahora mismo:

```bash
sudo systemctl disable --now wpa_supplicant
```

```text
Removed '/etc/systemd/system/multi-user.target.wants/wpa_supplicant.service'.
Removed '/etc/systemd/system/dbus-fi.w1.wpa_supplicant1.service'.
```

Comprobamos que quedó apagado y que la red sigue andando:

```bash
systemctl is-enabled wpa_supplicant
systemctl is-active wpa_supplicant
pgrep -a wpa_supplicant
ping -c 2 10.0.2.2
```

```text
disabled
inactive
PING 10.0.2.2 (10.0.2.2) 56(84) bytes of data.
64 bytes from 10.0.2.2: icmp_seq=1 ttl=64 time=0.618 ms
64 bytes from 10.0.2.2: icmp_seq=2 ttl=64 time=0.400 ms

--- 10.0.2.2 ping statistics ---
2 packets transmitted, 2 received, 0% packet loss, time 1033ms
rtt min/avg/max/mdev = 0.400/0.509/0.618/0.109 ms
```

`disabled` e `inactive` confirman las dos cosas. `pgrep` no imprime nada porque ya no hay ningún proceso. El `ping` al anfitrión de VirtualBox (`10.0.2.2`) sigue contestando, así que apagarlo no afectó la red. En una notebook con wifi esto cortaría la conexión: apagar siempre depende de lo que hace el equipo.

Si querés volver atrás: `sudo systemctl enable --now wpa_supplicant`.

## 4. Cómo está configurado sshd

SSH es la única puerta que la VM Debian deja abierta, así que conviene saber con qué opciones corre. `sshd -T` muestra la configuración que sshd está usando de verdad, con los valores por default incluidos. Es más confiable que leer el archivo, porque un `Include` o una opción repetida pueden cambiar el resultado.

```bash
sudo sshd -T | grep -E "^(port|permitrootlogin|passwordauthentication|pubkeyauthentication|maxauthtries|x11forwarding) "
```

```text
port 22
maxauthtries 6
permitrootlogin without-password
pubkeyauthentication yes
passwordauthentication yes
x11forwarding yes
```

Acá solo miramos y comparamos con lo que vimos en la [clase 18](https://linux.idepba.com.ar/clase18.html#/hardening_de_sshd):

- `permitrootlogin without-password` es el nombre viejo de `prohibit-password`: root no entra con contraseña. La clase 18 pedía `no`.
- `passwordauthentication yes` permite entrar con contraseña. Con el hardening completo de la clase 18 tendría que decir `no` y entrar solo con clave.

No cambies nada ahora. Apagar `PasswordAuthentication` deja afuera a quien todavía no copió su clave pública. Anotá los valores de tu VM: en el [Laboratorio 22.3](lab22.3.md) este `yes` hace falta.

## 5. Cuentas con shell y administradores

Cada cuenta con shell es una puerta más. Se mira quién puede abrir una sesión, quién puede usar `sudo` y qué cuentas tienen contraseña. Las cuentas de servicio tienen shell `nologin` o `false`, así que las dejamos afuera del listado. También `sync`, una cuenta histórica que no abre sesión:

```bash
getent passwd | awk -F: '$7 !~ /(nologin|false|sync)$/'
```

```text
root:x:0:0:root:/root:/bin/bash
cristian:x:1000:1000:cristian,,,:/home/cristian:/bin/bash
ana:x:1001:1001:Ana,,,:/home/ana:/bin/bash
bruno:x:1002:1002:Bruno,,,:/home/bruno:/bin/bash
```

En tu VM la lista depende de las cuentas que hayas creado en otros laboratorios (acá `ana` y `bruno` son del Laboratorio 7). Para cada cuenta, preguntate si todavía hace falta.

Ahora quién puede ser administrador y cómo está la contraseña de cada cuenta. `passwd -S` informa el estado: `L` es contraseña bloqueada y `P`, contraseña puesta.

```bash
getent group sudo
sudo passwd -S root
sudo passwd -S -a | awk '$2 == "P"'
```

```text
sudo:x:27:cristian
root L 2026-08-27 0 99999 7 -1
cristian P 2026-08-27 0 99999 7 -1
ana P 2026-09-25 0 99999 7 -1
bruno P 2026-09-25 0 99999 7 -1
```

`root` está bloqueada (`L`): nadie entra como root con contraseña y el administrador trabaja con `sudo`. El grupo `sudo` lista a quienes pueden usarlo. La última orden lista todas las cuentas con contraseña puesta. Anotá quién está en `sudo` y qué cuentas con contraseña no esperabas.

## 6. Firewall

El firewall es otra capa: aunque un servicio escuche, la regla por default decide si alguien llega a él. Se mira con `ufw`, el que usamos en la [clase 22](https://linux.idepba.com.ar/clase22.html).

```bash
command -v ufw || echo "ufw no instalado"
sudo ufw status verbose
```

En una VM Debian de fábrica no está instalado y la salida es:

```text
ufw no instalado
sudo: ufw: command not found
```

Eso quiere decir que la VM Debian no tiene firewall: todo lo que escucha queda expuesto. Este laboratorio no lo instala. Cómo se arma está en la [clase 22](https://linux.idepba.com.ar/clase22.html) y en el [Laboratorio 21.1](../lab21/lab21.1.md); en el [Laboratorio 22.2](lab22.2.md) también se instala y se activa con lo mínimo.

Si ya lo tenés activo (por ejemplo, porque hiciste el 21.1), la salida se parece a esta:

```text
Status: active
Logging: on (low)
Default: deny (incoming), allow (outgoing), disabled (routed)
New profiles: skip

To                         Action      From
--                         ------      ----
22/tcp                     ALLOW IN    Anywhere
80/tcp                     ALLOW IN    Anywhere
8080/tcp                   REJECT IN   Anywhere
22/tcp (v6)                ALLOW IN    Anywhere (v6)
80/tcp (v6)                ALLOW IN    Anywhere (v6)
8080/tcp (v6)              REJECT IN   Anywhere (v6)
```

`Default: deny (incoming)` es la regla por default: lo que no tiene una regla propia se descarta. Después, cada línea es un puerto abierto o rechazado. Compará con lo que viste en el paso 1: cada puerto que escucha tendría que tener una razón para estar abierto. Anotá si hay firewall y qué deja pasar.

## 7. Registros

Los registros dicen quién intentó entrar. En Debian, sshd escribe en el journal (la [clase 14](https://linux.idepba.com.ar/clase14.html#/journalctl)). Los intentos con contraseña equivocada aparecen como `Failed password`:

```bash
sudo journalctl -u ssh -g "Failed password" --no-pager | tail -n 4
```

En una VM sin intentos fallidos no imprime nada. Para tener algo que mirar, generamos un par de fallos desde la propia Debian. Probá entrar a un usuario que no existe y a tu usuario con una contraseña mala. Escribí lo que quieras cuando pida la contraseña:

```bash
ssh falso@localhost
ssh cristian@localhost
```

La primera vez te pregunta si confiás en la huella del servidor: contestá `yes`. Cada comando pide la contraseña hasta tres veces; escribí cualquier cosa, o `Ctrl+C` para cortar. Después volvé a mirar:

```bash
sudo journalctl -u ssh -g "Failed password" --no-pager | tail -n 4
```

```text
nov 29 23:50:19 lab2-vm sshd-session[1165]: Failed password for invalid user falso from ::1 port 35802 ssh2
nov 29 23:50:23 lab2-vm sshd-session[1179]: Failed password for cristian from ::1 port 35816 ssh2
```

Cada línea tiene la fecha, el usuario y la dirección de origen. `invalid user` marca un nombre que no existe en la VM. Como entramos desde la misma VM, el origen es `::1`, la dirección local en IPv6. Si estuviste haciendo laboratorios, vas a ver también intentos desde `10.0.2.2`: esa es la dirección que ve la VM cuando te conectás desde tu equipo, por la NAT de VirtualBox. Para saber desde dónde vienen la mayoría de los fallos:

```bash
sudo journalctl -u ssh -g "Failed password" --no-pager | grep -o "from [0-9a-f:.]* port" | sort | uniq -c | sort -rn | head -n 4
```

```text
     37 from 10.0.2.2 port
      2 from ::1 port
```

Los de `10.0.2.2` vienen de pruebas anteriores con contraseña equivocada. Si alguna dirección tuviera cientos de fallos seguidos, sería un ataque en curso: es lo que corta fail2ban en el [Laboratorio 22.3](lab22.3.md). Anotá cuántos fallos tenés y desde dónde.

## 8. Un módulo que no se usa: Copy Fail

Copy Fail (CVE-2026-31431) fue una falla en `algif_aead`, un módulo del kernel que casi no se usa en un servidor. Hasta que salió el kernel corregido, la mitigación era no dejar que el módulo se cargue (detalle en [copy.fail](https://copy.fail/)). El kernel de esta VM ya trae el arreglo: lo hacemos para practicar la mitigación, que sirve para cualquier módulo que no se necesite.

Primero vemos qué haría el sistema hoy si alguien pidiera cargar el módulo. `modprobe -n -v` simula la carga y muestra los pasos sin ejecutarlos:

```bash
uname -r
sudo modprobe -n -v algif_aead
lsmod | grep -c algif_aead
```

```text
6.12.113+deb13-amd64
insmod /lib/modules/6.12.113+deb13-amd64/kernel/crypto/af_alg.ko.xz
insmod /lib/modules/6.12.113+deb13-amd64/kernel/crypto/algif_aead.ko.xz
0
```

Dice que cargaría `af_alg` y después `algif_aead`. El `0` de `lsmod` indica que ahora no está cargado. Bloqueamos el módulo con una regla `install` que, en vez de cargarlo, ejecuta `/bin/false`:

```bash
echo "install algif_aead /bin/false" | sudo tee /etc/modprobe.d/copyfail.conf
sudo modprobe -n -v algif_aead
```

```text
install algif_aead /bin/false
insmod /lib/modules/6.12.113+deb13-amd64/kernel/crypto/af_alg.ko.xz
install /bin/false
```

Ahora la simulación termina en `install /bin/false`: el módulo no se carga. Para comprobarlo de verdad, pedimos la carga:

```bash
sudo modprobe algif_aead
echo $?
lsmod | grep -E "algif|af_alg"
```

```text
modprobe: ERROR: Error running install command '/bin/false' for module algif_aead: retcode 1
modprobe: ERROR: could not insert 'algif_aead': Invalid argument
1
af_alg                 36864  0
```

`modprobe` falla con código 1 y `algif_aead` no aparece en `lsmod`. `af_alg` sí quedó cargado: es una dependencia que se cargó antes de que fallara la regla, y sola no hace nada.

> [!NOTE]
> El archivo queda en la VM. Para volver atrás: `sudo rm /etc/modprobe.d/copyfail.conf`.

## Resumen del laboratorio

- Hardening es una revisión con una lista corta que se repite: qué escucha, qué arranca, cómo está sshd, qué cuentas hay, si hay firewall y qué dicen los registros.
- `sudo ss -tulpn` muestra los puertos que escuchan y qué proceso los atiende. Una dirección `0.0.0.0` es alcanzable desde afuera y `127.0.0.1`, solo desde la VM.
- `systemctl list-unit-files --state=enabled` muestra lo que arranca solo y `list-units --state=running`, lo que corre ahora. Lo que no se usa se apaga con `systemctl disable --now`, y se comprueba con `is-enabled` e `is-active`.
- `sshd -T` muestra la configuración real de sshd. Se compara con la clase 18 antes de cambiar algo.
- `getent passwd`, `getent group sudo` y `passwd -S` dicen quién tiene shell, quién es administrador y qué contraseñas están puestas o bloqueadas.
- `ufw status verbose` muestra si hay firewall y su regla por default. Sin firewall, todo lo que escucha queda expuesto.
- `journalctl -u ssh -g "Failed password"` muestra los intentos fallidos y desde dónde llegan.
- `install algif_aead /bin/false` en `/etc/modprobe.d/` impide que un módulo se cargue, y `modprobe -n -v` permite comprobarlo sin ejecutar nada.

## Enlaces útiles y referencias

- Ayuda: `man ss`, `man systemctl`, `man sshd_config`, `man passwd`, `man journalctl`, `man modprobe.d`.
- Clase 23: [presentación](https://linux.idepba.com.ar/clase23.html).
- Anterior: [Laboratorio 21.2 - Firewall con firewalld en Rocky Linux](../lab21/lab21.2.md).
- Siguiente: [Laboratorio 22.2 - VPN con WireGuard entre Debian y Rocky](lab22.2.md).

-----

<p align="center">
<img src="../img/logos.footer.gray.webp">
</p>
