# TP final - Instalar un servidor GNU/Linux

[![Debian 13](https://img.shields.io/badge/Debian-13-A81D33?logo=debian&logoColor=white)](https://www.debian.org/)
![Entrega](https://img.shields.io/badge/Entrega-hasta%20el%2011%2F12-orange)
![Calificación](https://img.shields.io/badge/Calificaci%C3%B3n-aprobado%20%2F%20no%20aprobado-blue)

## Objetivo

Instalar desde cero un servidor Debian, dejarlo con un acceso y un firewall en buen estado y entregar la evidencia que genera un script corrector. Usás lo que vimos en el curso: instalación y particiones, usuarios, paquetes, SSH y firewall.

Se entrega un archivo `<nombre>.<apellido>.tar.gz` en la [sección del TP final en Moodle](https://campus.idep.atepba.org.ar/course/section.php?id=361).

- Consultas: 4/12 y 11/12 horario de cursada.
- **La entrega cierra el 11 de diciembre 23:59hs**.

> [!NOTE]
> Esta consigna dice qué tiene que quedar hecho en cada punto. Los pasos los armás vos con lo que practicaste en el curso: cada punto enlaza la clase y el laboratorio donde se vio.

## Antes de empezar

- Descargá la imagen mini de Debian 13: [`mini.iso`](https://deb.debian.org/debian/dists/trixie/main/installer-amd64/current/images/netboot/mini.iso) (unos 64 MB). Es todavía más chica que la `netinst` del [Laboratorio 2](../lab2/lab2.md): trae solo el instalador en modo texto (ncurses) y baja todo lo demás de internet durante la instalación, así que la VM necesita red desde el principio.
- Si preferís el instalador gráfico, usá la imagen `netinst` y seguí el [Laboratorio 2](../lab2/lab2.md) tal cual, con la opción **Graphical install**. Se descarga de la [página de Debian netinst](https://www.debian.org/distrib/netinst) o, directo, de la [carpeta de imágenes amd64](https://cdimage.debian.org/debian-cd/current/amd64/iso-cd/): es el archivo `debian-13.X.0-amd64-netinst.iso`, con el número de la versión que esté publicada. El resultado es el mismo con cualquiera de las dos imágenes.
- Creá una VM nueva en VirtualBox con 1 GB de RAM y el disco de 20 GB que propone por default. Tildá EFI, como en el Laboratorio 2. Si VirtualBox no reconoce el sistema por la imagen, elegí a mano `Linux` / `Debian (64-bit)`.
- Sin entorno de escritorio: aunque uses el instalador gráfico, el servidor queda solo con la terminal.
- Tomá una instantánea al terminar cada punto. Si algo sale mal, volvés atrás sin reinstalar.

## Lo que tiene que quedar

| # | Punto | Se vio en |
| :--- | :--- | :--- |
| 1 | Instalación con `/home` y `/var` en particiones separadas y nombre de equipo `tp-<apellido>` | [Clase 3](https://linux.idepba.com.ar/clase3.html), [Lab 2](../lab2/lab2.md) |
| 2 | Usuario administrador con `sudo` y cuenta root deshabilitada | [Clase 8](https://linux.idepba.com.ar/clase8.html), [Lab 7](../lab7/lab7.md) |
| 3 | Sistema al día y con actualizaciones automáticas | [Clase 11](https://linux.idepba.com.ar/clase11.html), [Clase 16](https://linux.idepba.com.ar/clase16.html#/actualizaciones_automaticas) |
| 4 | SSH solo con clave y sin ingreso de root | [Clase 18](https://linux.idepba.com.ar/clase18.html), [Lab 17](../lab17/lab17.md) |
| 5 | Firewall activo con regla por default y límite de intentos en SSH | [Clase 22](https://linux.idepba.com.ar/clase22.html), [Clase 23](https://linux.idepba.com.ar/clase23.html) |
| 6 | Bitácora en `~/bitacora.txt` | [Clase 7](https://linux.idepba.com.ar/clase7.html#/nano1), [Lab 6](../lab6/lab6.md) |

## 1. Instalación y particiones

La idea es separar lo que crece solo (`/var` guarda logs y datos de servicios) y lo del usuario (`/home`) del resto del sistema. Si una se llena, la raíz sigue funcionando. Repasá la [clase 3](https://linux.idepba.com.ar/clase3.html#/esquema_vm) y la [clase 12](https://linux.idepba.com.ar/clase12.html#/etc_fstab).

Tamaños sugeridos para el disco de 20 GB:

| Partición | Tamaño |
| :--- | :--- |
| ESP (`/boot/efi`) | 1 GB |
| `/` | 8 GB |
| `/var` | 4 GB |
| swap (intercambio) | 1 GB |
| `/home` | el resto, unos 6 GB |

Lo que tiene que quedar:

- Particiones comunes, sin LVM, en ext4.
- `/home` y `/var` montadas en particiones propias. Es lo que controla el corrector; los tamaños son una sugerencia.
- Nombre de equipo `tp-<apellido>`, por ejemplo `tp-perez`. Se escribe en la pantalla de red del instalador.
- Sin entorno gráfico.

Seguí el [Laboratorio 2](../lab2/lab2.md), con estas diferencias:

- Después de configurar la red, el instalador te pide elegir un servidor espejo (mirror) de donde bajar los paquetes. Elegí uno de Argentina o el que viene por default, `deb.debian.org`.
- En el particionado elegí el modo manual, no el guiado. Creá las particiones de la tabla y asignales los puntos de montaje. La ESP no lleva punto de montaje: en «Utilizar como» elegí que sea partición de sistema EFI.
- En la selección de programas, dejá tildado el servidor SSH, como en el Lab 2.

> [!TIP]
> Cuando termine la instalación, armá en VirtualBox la regla de reenvío del puerto 2224 al 22 de la VM (ver el [punto 4](#4-ssh)) y entrá desde una terminal de tu equipo:
>
> ```bash
> ssh -p 2224 usuario@localhost
> ```
>
> Reemplazá `usuario` por el tuyo. De ahí en adelante trabajá por SSH: podés copiar y pegar, y es como se administra un servidor de verdad.

## 2. Usuario y root

Nadie entra como root: se entra con un usuario propio y se sube a root solo cuando hace falta, con `sudo`. Así queda registrado quién hizo cada cosa. Lo repasás en la [clase 8](https://linux.idepba.com.ar/clase8.html#/repaso_root_y_sudo).

Lo que tiene que quedar:

- Un usuario con tu nombre, en el grupo `sudo`.
- La cuenta root deshabilitada, o sea, con la contraseña bloqueada.

Si lo hiciste bien en el instalador, ya está hecho: dejá en blanco la contraseña de root, como en el [Laboratorio 2](../lab2/lab2.md), y el instalador bloquea root y pone a tu usuario en `sudo`. Comprobá que `sudo` funciona antes de seguir.

## 3. Paquetes y actualizaciones automáticas

Un servidor con parches sin aplicar es un blanco fácil. Primero lo ponés al día a mano, y después lo dejás para que se mantenga solo. Está en la [clase 11](https://linux.idepba.com.ar/clase11.html) y la [clase 16](https://linux.idepba.com.ar/clase16.html#/actualizaciones_automaticas).

Lo que tiene que quedar:

- Sin actualizaciones pendientes, con `apt`. El corrector necesita internet para comprobarlo.
- `unattended-upgrades` instalado y activo, como en la [parte Debian del Laboratorio 15.2](../lab15/lab15.2.md#debian-unattended-upgrades).

## 4. SSH

Un servidor se administra por la red, y SSH con contraseña se puede atacar por fuerza bruta. Por eso el ingreso queda solo con clave y sin root. Lo viste en la [clase 18](https://linux.idepba.com.ar/clase18.html#/hardening_de_sshd) y en el [Laboratorio 17](../lab17/lab17.md).

Lo que tiene que quedar:

- El servidor SSH activo en el puerto 22 de la VM. Se elige en la selección de programas del instalador, como en el Lab 2.
- En VirtualBox, una regla de reenvío del puerto 2224 de tu equipo al 22 de la VM. Se arma como en el [Laboratorio 3](../lab3/lab3.md), con 2224 en lugar de 2222: el 2222 y el 2223 quedan para las VM del curso, y así `ssh` no confunde una VM con otra.
- Un par de claves generado en tu equipo (el anfitrión) y la clave pública copiada al usuario de la VM, en `~/.ssh/authorized_keys`. Mirá [generar el par](https://linux.idepba.com.ar/clase18.html#/generar_el_par_de_claves) y [copiar la clave al servidor](https://linux.idepba.com.ar/clase18.html#/copiar_la_clave_al_servidor). Si tu equipo tiene Windows, seguí el instructivo [Claves SSH desde Windows](claves-ssh-windows.md): ahí no existe `ssh-copy-id` y la copia se hace de otra forma.
- Por lo menos un ingreso con esa clave. El corrector lo busca en el registro del servicio `ssh`.
- `PermitRootLogin no` y `PasswordAuthentication no` en la configuración de `sshd`. Comprobá el resultado efectivo con `sshd -T`, como en la [clase 18](https://linux.idepba.com.ar/clase18.html#/comprobar_y_recargar).

> [!WARNING]
> Probá el ingreso con clave antes de apagar las contraseñas. Si apagás `PasswordAuthentication` sin tener la clave funcionando, te quedás sin acceso por la red. Para recuperarlo hay que entrar por la consola de VirtualBox.

## 5. Firewall

El firewall decide qué entra al servidor. La regla por default es denegar todo lo que entra y abrir solo lo necesario, que acá es SSH. Usá ufw: mirá [ufw, una capa simple](https://linux.idepba.com.ar/clase22.html#/ufw_una_capa_simple), [regla por default y SSH primero](https://linux.idepba.com.ar/clase22.html#/regla_por_default_y_ssh_primero) y el [Laboratorio 21.1](../lab21/lab21.1.md).

Lo que tiene que quedar:

- ufw activo, con la entrada denegada por default y SSH permitido.
- Un límite de intentos en SSH. Hay dos caminos, el que prefieras: `ufw limit ssh` ([clase 22](https://linux.idepba.com.ar/clase22.html#/limit_frenar_los_intentos_repetidos)) o fail2ban con la jaula `sshd`, que en Debian viene habilitada ([clase 23](https://linux.idepba.com.ar/clase23.html#/fail2ban_jail_local), [Laboratorio 22.3](../lab22/lab22.3.md)).

> [!WARNING]
> Si activás ufw sin permitir antes SSH, te quedás afuera. Ver [cómo no quedarse afuera](https://linux.idepba.com.ar/clase22.html#/como_no_quedarse_afuera).

## 6. Bitácora

Dejá un archivo `~/bitacora.txt` en el directorio personal del usuario administrador, escrito con `nano` ([clase 7](https://linux.idepba.com.ar/clase7.html#/nano1)). Respondé las tres preguntas con unas pocas líneas cada una. Numerá las respuestas `1.`, `2.` y `3.`, como en el ejemplo:

1. ¿Qué te costó más y cómo lo resolviste?
2. ¿Qué harías distinto si lo instalaras de nuevo?
3. ¿Qué tiene que saber otra persona para administrar este servidor? Cómo se entra, con qué usuario, qué deja pasar el firewall y cómo se actualiza.

Por ejemplo, para la tercera:

```text
3. Se entra por SSH al puerto 2224 del anfitrión, con el usuario maria y mi clave
privada. No hay contraseña ni acceso de root. El firewall solo deja pasar SSH y
limita los intentos repetidos. Las actualizaciones las instala unattended-upgrades
solo, y para aplicar una a mano se usa apt update y apt upgrade.
```

El corrector solo controla que el archivo exista y que las tres respuestas numeradas tengan algo escrito. Después la lee el docente.

## El corrector

El corrector es un script de Bash que revisa cada punto y te dice qué falta. Lo corrés dentro de la VM, con `sudo`, y necesita internet. Cuando generás la entrega, te pide nombre y apellido.

```bash
wget https://raw.githubusercontent.com/kity-linuxero/linux410-labs/main/tp-final/corregir-tp.sh
sudo bash corregir-tp.sh
```

Primero revisa las actualizaciones, que tarda un poco. Después muestra una línea por punto, y cuando algo falta, una pista con la clase donde se vio, sin el comando:

```text
Particiones /home y /var            [ok]
Nombre de equipo                    [ok]
Usuario administrador (cristian)    [ok]
Cuenta root deshabilitada           [ok]
Paquetes al día                     [falta]
  -> Quedan paquetes por actualizar (clase 11).
Actualizaciones automáticas         [ok]
SSH: root no entra                  [ok]
SSH: solo con clave                 [ok]
SSH: ingreso con clave registrado   [ok]
Firewall con regla por default      [ok]
Límite de intentos                  [falta]
  -> Hace falta un límite de intentos en SSH, con ufw (clase 22) o con fail2ban (clase 23).

Faltan 2 puntos. ¿Generar igual el archivo de entrega? [s/N]
```

Podés correrlo todas las veces que quieras. Corregí lo que falta y volvé a correrlo hasta que dé todo `[ok]`. Si faltan puntos, te pregunta si querés generar el archivo igual. Contestá que no mientras sigas trabajando.

## La entrega

Cuando el corrector da todo `[ok]`, pasa directo a generar el archivo. Si faltan puntos y decidís entregar con lo que tenés, contestá que sí a la pregunta del final. El corrector te pide nombre y apellido, crea el archivo en tu directorio personal de la VM y muestra su sha256. El nombre del archivo sale de tu nombre y apellido, en minúsculas y sin tildes: María Pérez queda `maria.perez.tar.gz`.

```text
Archivo de entrega: /home/maria/maria.perez.tar.gz
sha256: 3f9a1c...e07b
```

Anotá el sha256. Para entregar, seguí estos pasos.

### 1. Traer el archivo a tu equipo

El archivo está dentro de la VM, y Moodle lo abrís en el navegador de tu equipo. Para pasarlo usás `scp`, que copia archivos por SSH con la misma clave con la que entrás ([clase 18](https://linux.idepba.com.ar/clase18.html#/copiar_un_archivo)). Viene con el cliente SSH, tanto en Linux como en el PowerShell de Windows 10 y 11.

Abrí una terminal en tu equipo, no en la VM: la terminal de Linux o PowerShell en Windows. Pasate a la carpeta donde quieras dejar el archivo, por ejemplo el Escritorio (en Linux puede llamarse `~/Escritorio` o `~/Desktop`, según el idioma):

```bash
cd ~/Escritorio
```

En Windows:

```powershell
cd $env:USERPROFILE\Desktop
```

Después traé el archivo. Con el usuario `maria` y el archivo del ejemplo:

```bash
scp -P 2224 maria@localhost:maria.perez.tar.gz .
```

- `-P 2224` es el puerto de la regla de reenvío. En `scp` va con P mayúscula; en `ssh`, con p minúscula.
- `maria@localhost:` es tu usuario en la VM. Lo que sigue a los dos puntos es la ruta del archivo dentro de la VM, a partir de tu directorio personal.
- El punto final es la carpeta donde estás parado en tu equipo.

Va con la clave, así que no pide contraseña (o pide la frase de paso, si le pusiste una). Si anda bien, no muestra ningún error.

> [!WARNING]
> Si escribís `-p` en minúscula, `scp` toma `2224` como un archivo para copiar y se conecta al puerto 22 de tu propio equipo. El error se ve así:
>
> ```text
> cp: no se puede efectuar `stat' sobre '2224': No existe el archivo o el directorio
> ssh: connect to host localhost port 22: Connection refused
> scp: Connection closed
> ```
>
> Volvé a escribir la orden con `-P` mayúscula.

### 2. Comprobar que llegó entero

Calculá el sha256 en tu equipo y comparalo con el que mostró el corrector. Tienen que ser iguales.

```bash
sha256sum maria.perez.tar.gz
```

En Windows:

```powershell
Get-FileHash maria.perez.tar.gz
```

`Get-FileHash` lo muestra en mayúsculas. Es el mismo valor.

### 3. Subirlo al campus

En la tarea de la [sección del TP final](https://campus.idep.atepba.org.ar/course/section.php?id=361) del campus, subí el archivo `.tar.gz` y pegá el sha256 en el texto de la entrega.

El archivo no lleva archivos del sistema, solo la evidencia que el docente puede volver a revisar: la salida del corrector, el estado de la configuración y tu bitácora. Cada instalación es única, porque el archivo incluye datos que crea el instalador una sola vez, como el identificador de la máquina.

El hash no debe coincidir con el de ninguna entrega de otro alumno o alumna, y tampoco el machine-id.

> [!NOTE]
> Si volvés a correr el corrector y generás el archivo de nuevo, cambia el sha256 aunque no hayas tocado nada, porque el archivo guarda la fecha. Entregá el último y su sha256.

-----

<p align="center">
<img src="../img/logos.footer.gray.webp">
</p>
