# Claves SSH desde Windows

[![Windows 10 y 11](https://img.shields.io/badge/Windows-10%20%7C%2011-0078D6?logo=windows&logoColor=white)](https://learn.microsoft.com/es-es/windows-server/administration/openssh/openssh_install_firstuse)
![OpenSSH](https://img.shields.io/badge/OpenSSH-cliente-lightgrey?logo=openssh)
![TP final](https://img.shields.io/badge/TP%20final-punto%204-orange)

<!-- Sin probar en un Windows real: ver los comentarios "a verificar". -->

## Objetivo

Crear un par de claves en Windows, copiar la pública a la VM Debian del TP y entrar por SSH sin contraseña. Es el punto 4 de la [consigna del TP](tp-final.md).

En Linux, `ssh-copy-id` hace la copia con una sola orden. En Windows ese comando no existe, pero todo lo demás sí: Windows 10 y 11 traen el mismo cliente OpenSSH que usamos en el curso, y se usa desde PowerShell con los mismos comandos. Lo que cambia son las rutas y la forma de copiar la clave.

La teoría está en la [clase 18](https://linux.idepba.com.ar/clase18.html#/generar_el_par_de_claves).

### Punto de partida

- Windows 10 u 11.
- La VM del TP encendida, con el servidor SSH instalado y la regla de reenvío del puerto 2224 de tu equipo al 22 de la VM. Se arma como en el [Laboratorio 3](../lab3/lab3.md), con 2224 en lugar de 2222.
- Todavía con `PasswordAuthentication` encendido. La copia de la clave necesita entrar una vez con la contraseña.

> [!NOTE]
> Reemplazá `cristian` por tu usuario de la VM y `Cristian` por tu usuario de Windows. Las claves y las huellas que veas van a ser otras.

## 1. Abrir PowerShell

Abrí el menú Inicio, escribí `PowerShell` y abrí **Windows PowerShell**. No hace falta abrirlo como administrador. En Windows 11 también sirve **Terminal**, que abre PowerShell.

<!-- captura pendiente: menú Inicio con la búsqueda "PowerShell" -->

Comprobá que está el cliente SSH:

```powershell
ssh -V
```

```text
OpenSSH_for_Windows_9.5p1, LibreSSL 3.8.2
```

La versión puede ser otra. Si en lugar de eso dice que `ssh` no se reconoce como comando, hay que agregar el cliente OpenSSH desde **Configuración**, en **Sistema** > **Características opcionales** > **Agregar una característica** > **Cliente OpenSSH**. Microsoft lo explica en [Introducción a OpenSSH para Windows](https://learn.microsoft.com/es-es/windows-server/administration/openssh/openssh_install_firstuse).

<!-- a verificar en Windows: texto de la salida de ssh -V y la ruta del menú de Configuración en Windows 10 y en 11 -->

## 2. Generar el par de claves

```powershell
ssh-keygen -t ed25519
```

Te hace tres preguntas:

- Dónde guardarla: apretá Enter para aceptar la ruta que propone, `C:\Users\Cristian\.ssh\id_ed25519`.
- La frase de paso (passphrase), dos veces. Protege la clave privada si alguien te copia el archivo. Para el TP podés dejarla vacía apretando Enter. En un equipo de trabajo conviene ponerle una.

```text
Generating public/private ed25519 key pair.
Enter file in which to save the key (C:\Users\Cristian/.ssh/id_ed25519):
Created directory 'C:\\Users\\Cristian/.ssh'.
Enter passphrase (empty for no passphrase):
Enter same passphrase again:
Your identification has been saved in C:\Users\Cristian/.ssh/id_ed25519
Your public key has been saved in C:\Users\Cristian/.ssh/id_ed25519.pub
The key fingerprint is:
SHA256:Xk3w1lO0p3sQ9bW6Q7l0z0b3u5Jm3mW2t9r1y0e8a4c cristian@DESKTOP-ABC123
```

<!-- a verificar en Windows: salida real de ssh-keygen (las barras mezcladas son habituales en OpenSSH para Windows) -->

Quedan dos archivos en `C:\Users\Cristian\.ssh`:

| Archivo | Qué es |
| :--- | :--- |
| `id_ed25519` | La clave privada. No sale de tu equipo ni se comparte con nadie. |
| `id_ed25519.pub` | La clave pública. Es la que va al servidor. |

Si ya tenías una clave con ese nombre, `ssh-keygen` pregunta si la querés pisar. Contestá `n` y usá la que ya tenés.

## 3. Copiar la clave pública a la VM

Esta orden hace lo mismo que `ssh-copy-id`: lee tu clave pública y, por SSH, la agrega a `~/.ssh/authorized_keys` en la VM, con los permisos que pide el servidor (`700` para la carpeta y `600` para el archivo, como en la [clase 9](https://linux.idepba.com.ar/clase9.html)).

```powershell
type $env:USERPROFILE\.ssh\id_ed25519.pub | ssh -p 2224 cristian@localhost "mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
```

- `type` muestra el contenido de la clave pública, y `|` se lo pasa a `ssh`.
- `$env:USERPROFILE` es tu carpeta de usuario de Windows, `C:\Users\Cristian`.
- Lo que va entre comillas se ejecuta en la VM. `cat >>` agrega la clave al final del archivo, sin borrar las que ya hubiera.

Va todo en una sola línea. La primera vez que te conectás a la VM, `ssh` muestra la huella del servidor y pregunta si confiás: contestá `yes`. Después pide la contraseña de tu usuario en la VM. Si no muestra nada más, salió bien.

<!-- a verificar en Windows: que la tubería de Windows PowerShell 5.1 deje la clave bien en authorized_keys (saltos de línea CRLF) -->

### Si preferís hacerlo a mano

Mostrá la clave pública y seleccionala con el mouse:

```powershell
type $env:USERPROFILE\.ssh\id_ed25519.pub
```

```text
ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIL0q8w2m4c7Yy3V0q4m1d0X9pQ3h2n6b8T1k5j7r9s0a cristian@DESKTOP-ABC123
```

Es una sola línea. Entrá a la VM con la contraseña (`ssh -p 2224 cristian@localhost`) y, ya adentro:

```bash
mkdir -p ~/.ssh
chmod 700 ~/.ssh
nano ~/.ssh/authorized_keys
```

Pegá la línea con el botón derecho del mouse, guardá con Ctrl+O y salí con Ctrl+X. Después:

```bash
chmod 600 ~/.ssh/authorized_keys
```

Pegala desde la sesión de SSH en PowerShell, no en la ventana de VirtualBox: la consola de la VM no recibe lo que copiás en Windows.

## 4. Probar el ingreso con la clave

Salí de la VM si estabas adentro y volvé a entrar:

```powershell
ssh -p 2224 cristian@localhost
```

- Si entra sin pedir nada, la clave funciona.
- Si le pusiste frase de paso, la pide: `Enter passphrase for key`. Eso también es entrar con la clave.
- Si pide `cristian@localhost's password:`, la clave no se usó. Revisá el paso 3.

Recién cuando esto funciona, apagá las contraseñas en `sshd` (punto 4 de la consigna).

## 5. Copiar la entrega

Cuando el corrector genere el archivo, lo traés a Windows con `scp`, que también viene con el cliente OpenSSH. Los pasos están en la sección «La entrega» de la [consigna del TP](tp-final.md#la-entrega). En PowerShell queda así, con el archivo del ejemplo:

```powershell
cd $env:USERPROFILE\Desktop
scp -P 2224 cristian@localhost:cristian.perez.tar.gz .
Get-FileHash cristian.perez.tar.gz
```

El archivo queda en el Escritorio. `Get-FileHash` calcula el sha256, el mismo que mostró el corrector, en mayúsculas.

## Errores frecuentes

| Mensaje | Qué pasa |
| :--- | :--- |
| `ssh: connect to host localhost port 2224: Connection refused` | La VM está apagada, todavía arranca o falta la regla de reenvío 2224→22. |
| `WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!` | Reinstalaste la VM del TP y la nueva tiene otra huella. Borrá la vieja con `ssh-keygen -R "[localhost]:2224"` y volvé a conectarte. |
| `Permission denied (publickey)` | Ya apagaste las contraseñas y la clave no está en la VM, o quedó mal copiada. Entrá por la consola de VirtualBox, volvé a encender `PasswordAuthentication` y repetí el paso 3. |
| `'ssh' no se reconoce como nombre de un cmdlet` | Falta el cliente OpenSSH. Mirá el paso 1. |
| `ssh: connect to host localhost port 22: Connection refused` al usar `scp` | Escribiste `-p` en minúscula. En `scp` el puerto va con `-P` mayúscula. |

El aviso de huella cambiada es el comportamiento correcto: `ssh` avisa que del otro lado hay un servidor distinto al que conocía.

## Más información

- [Administración de claves de OpenSSH](https://learn.microsoft.com/es-es/windows-server/administration/openssh/openssh_keymanagement), en la documentación de Microsoft.
- [Clase 18: acceso remoto seguro](https://linux.idepba.com.ar/clase18.html) y [Laboratorio 17](../lab17/lab17.md).

-----

<p align="center">
<img src="../img/logos.footer.gray.webp">
</p>
