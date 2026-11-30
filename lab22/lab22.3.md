# Laboratorio 22.3 - fail2ban en Debian (opcional)

## Objetivo

- Instalar fail2ban en la VM Debian y comprobar que la jaula `sshd` viene activa.
- Ajustar la jaula para que banee a los tres intentos fallidos.
- Atacar la VM Debian desde la VM Rocky con contraseñas equivocadas, ver el ban y desbanear.
- Agregar la red interna a `ignoreip` y comprobar que ya no banea.

### Punto de partida

- La VM Debian del curso, con la cuenta administradora (por ejemplo `cristian`) y el acceso por SSH del [Laboratorio 3](../lab3/lab3.md) (puerto 2222).
- La VM Rocky Linux, con la cuenta `usuario` (contraseña `linux410`) y acceso por SSH en el puerto 2223.
- La red interna `redcurso` entre las dos VM: Debian `192.168.50.10` y Rocky `192.168.50.20`.

No hace falta haber hecho otros laboratorios. Si la red interna no está armada, hacé el [paso 0 del Laboratorio 22.2](lab22.2.md#0-preparación-la-red-interna) (o el [del 21.1](../lab21/lab21.1.md#0-preparación-la-red-interna)) y volvé acá. Si ya hiciste el 22.2, la red está lista. El laboratorio es opcional: complementa lo visto en la clase sobre registros y fail2ban. La teoría está en la [clase 23](https://linux.idepba.com.ar/clase23.html).

> [!IMPORTANT]
> **¿No tenés la VM Rocky?** Descargá `Lab_Rocky.ova` y `Lab_Rocky.ova.sha256` de [linux-files.idep.atepba.org.ar](https://linux-files.idep.atepba.org.ar/) y seguí los pasos 2 a 4 del [Laboratorio 10.2](../lab10/lab10.2.md): comprobar la descarga, importar la VM e iniciarla. Hacen falta unos 6 GB libres en la anfitriona. Si la VM Rocky ya tiene reglas de reenvío de otros laboratorios, no las toques.

> [!WARNING]
> **Nunca pruebes el ataque desde tu equipo.** Con la NAT de VirtualBox, todo lo que entra por `ssh -p 2222 ...` llega a la VM Debian desde la misma dirección, `10.0.2.2`. Si esa dirección se banea, perdés el acceso por SSH a tu VM. Por eso el ataque sale desde la VM Rocky, que entra por la red interna con su propia dirección. Si te quedaras sin acceso, entrá por la consola de la VM en VirtualBox y corré `sudo fail2ban-client unban --all`.

> [!NOTE]
> Reemplazá `cristian` por tu usuario. Las fechas, los tiempos y los números de proceso de tus salidas van a ser otros. Las salidas de `apt` están recortadas y se marca con `...`. En las salidas de `fail2ban-client` las columnas están separadas por tabulaciones, que acá se muestran como espacios.

### Qué vamos a armar

La VM Debian es la que se protege y la VM Rocky hace de atacante:

| VM | Papel | Placa | Dirección |
| :--- | :--- | :--- | :--- |
| Debian | protegida con fail2ban | `enp0s8` (red `redcurso`) | `192.168.50.10/24` |
| Rocky | ataca con contraseñas equivocadas | `enp0s8` (red `redcurso`) | `192.168.50.20/24` |

Cada paso dice dónde se trabaja:

- **En la VM Debian.** Una terminal con `ssh -p 2222 cristian@localhost`. El prompt dice `cristian@lab2-vm`.
- **En la VM Rocky.** Una terminal con `ssh -p 2223 usuario@localhost`. El prompt dice `[usuario@localhost ~]$`.

## 1. Comprobar que se puede entrar con contraseña

fail2ban cuenta intentos fallidos con contraseña. Si la VM Debian solo aceptara claves, no habría contraseñas que adivinar y no veríamos nada. Mirá cómo está sshd, como en el [Laboratorio 22.1](lab22.1.md).

**En la VM Debian:**

```bash
sudo sshd -T | grep -E "^(passwordauthentication|maxauthtries) "
```

```text
maxauthtries 6
passwordauthentication yes
```

Tiene que decir `passwordauthentication yes`. Si dice `no` (porque endureciste sshd en el Laboratorio 18), el ataque de este laboratorio no genera `Failed password`: para probar, ponelo temporalmente en `yes` en `/etc/ssh/sshd_config.d/` y volvé a cargar sshd con `sudo systemctl reload ssh`.

## 2. Instalar fail2ban

fail2ban lee los registros, cuenta los fallos por dirección y, cuando alguien pasa el límite, le arma una regla en el firewall. Cada servicio vigilado se llama **jaula** (_jail_). En Debian, el paquete trae una jaula para `sshd` ya encendida.

**En la VM Debian:**

```bash
sudo apt update
sudo apt install -y fail2ban
```

```text
Installing:
  fail2ban

Installing dependencies:
  python3-autocommand       python3-more-itertools  python3-systemd
  python3-inflect           python3-pkg-resources   python3-typeguard
  python3-jaraco.context    python3-pyasyncore      python3-typing-extensions
  python3-jaraco.functools  python3-pyinotify       python3-zipp
  python3-jaraco.text       python3-setuptools      whois

Summary:
  Upgrading: 0, Installing: 16, Removing: 0, Not Upgrading: 44
  Download size: 1.861 kB
  Space needed: 9.106 kB / 16,6 GB available
...
Created symlink '/etc/systemd/system/multi-user.target.wants/fail2ban.service' → '/usr/lib/systemd/system/fail2ban.service'.
```

Son 16 paquetes nuevos. El servicio arranca solo. Miramos las jaulas:

```bash
sudo fail2ban-client status
sudo fail2ban-client status sshd
```

```text
Status
|- Number of jail:	1
`- Jail list:	sshd
Status for the jail: sshd
|- Filter
|  |- Currently failed:	0
|  |- Total failed:	0
|  `- Journal matches:	_SYSTEMD_UNIT=ssh.service + _COMM=sshd
`- Actions
   |- Currently banned:	0
   |- Total banned:	0
   `- Banned IP list:	
```

Hay una jaula, `sshd`. `Currently failed` son los fallos que está contando ahora, `Total failed` los de toda la sesión y `Currently banned` las direcciones bloqueadas. Las cuatro cifras están en 0 porque todavía no pasó nada. Debian lee los registros de `ssh` desde el journal (`Journal matches`).

Estos son los valores de fábrica, que trae el archivo `/etc/fail2ban/jail.conf`:

```bash
sudo fail2ban-client get sshd maxretry
sudo fail2ban-client get sshd findtime
sudo fail2ban-client get sshd bantime
```

```text
5
600
600
```

`maxretry` son los fallos permitidos, `findtime` la ventana en que se cuentan y `bantime` cuánto dura el ban, los dos en segundos: 5 fallos en 10 minutos y un ban de 10 minutos.

## 3. Ajustar la jaula

`jail.conf` no se edita, porque una actualización del paquete puede pisarlo. Los cambios van en `jail.local`, que tiene prioridad. Ponemos tres fallos como máximo, una ventana de 10 minutos, un ban de 5 minutos y la propia VM (`127.0.0.1/8` y `::1`) en `ignoreip`, la lista de direcciones que nunca se banean:

**En la VM Debian:**

```bash
sudo tee /etc/fail2ban/jail.local <<'EOF'
[sshd]
enabled = true
maxretry = 3
findtime = 10m
bantime = 5m
ignoreip = 127.0.0.1/8 ::1
EOF
sudo fail2ban-client -t
```

```text
[sshd]
enabled = true
maxretry = 3
findtime = 10m
bantime = 5m
ignoreip = 127.0.0.1/8 ::1
OK: configuration test is successful
```

`tee` muestra lo que escribió y `fail2ban-client -t` prueba que la configuración no tenga errores, como `sshd -t` hace con SSH. Reiniciamos fail2ban y comprobamos los valores:

```bash
sudo systemctl restart fail2ban
sudo fail2ban-client get sshd maxretry
sudo fail2ban-client get sshd bantime
sudo fail2ban-client get sshd ignoreip
```

```text
3
300
These IP addresses/networks are ignored:
|- 127.0.0.0/8
`- ::1
```

`maxretry` pasó a 3 y `bantime` a 300 segundos. Todavía no hay ninguna regla en el firewall: fail2ban la crea recién cuando banea a alguien.

## 4. El ataque, desde la VM Rocky

Desde la VM Rocky nos conectamos a la VM Debian y escribimos la contraseña mal. Hacelo a mano: entrá con tu usuario de la VM Debian y, cuando pida la contraseña, escribí algo que no sea la tuya.

**En la VM Rocky:**

```bash
ssh cristian@192.168.50.10
```

La primera vez, ssh pregunta si confiás en la huella del servidor: contestá `yes`. Eso no cuenta como fallo. Después pide la contraseña. Escribí una equivocada y Enter, tres veces seguidas (lo que escribís no se ve):

```text
cristian@192.168.50.10's password:
Permission denied, please try again.
cristian@192.168.50.10's password:
Permission denied, please try again.
cristian@192.168.50.10's password:
cristian@192.168.50.10: Permission denied (publickey,password).
```

Una sola orden `ssh` ya alcanza: `ssh` pregunta la contraseña tres veces por conexión y `maxretry` es 3. En la VM Rocky no queda ninguna señal del ban. Vamos a mirar en la VM Debian.

**En la VM Debian:**

```bash
sudo fail2ban-client status sshd
sudo nft list ruleset
```

```text
Status for the jail: sshd
|- Filter
|  |- Currently failed:	0
|  |- Total failed:	3
|  `- Journal matches:	_SYSTEMD_UNIT=ssh.service + _COMM=sshd
`- Actions
   |- Currently banned:	1
   |- Total banned:	1
   `- Banned IP list:	192.168.50.20
table inet f2b-table {
	set addr-set-sshd {
		type ipv4_addr
		elements = { 192.168.50.20 }
	}

	chain f2b-chain {
		type filter hook input priority filter - 1; policy accept;
		tcp dport 22 ip saddr @addr-set-sshd reject with icmp port-unreachable
	}
}
```

`Total failed` cuenta los 3 fallos y `Currently banned` marca 1 dirección, la de la VM Rocky. Si el ban no aparece enseguida, esperá un par de segundos y repetí el comando.

Abajo, `nft list ruleset` muestra la regla que armó fail2ban: la tabla `f2b-table` tiene un conjunto con las direcciones baneadas y una cadena que rechaza (`reject`) lo que llega al puerto 22 desde ellas. Debian usa `nftables` como firewall, y no aparece ninguna regla hasta que hay un ban. La línea del ban está en el registro de fail2ban:

```bash
sudo tail -n 2 /var/log/fail2ban.log
```

```text
2026-11-30 00:06:51,686 fail2ban.filter         [1454]: INFO    [sshd] Found 192.168.50.20 - 2026-11-30 00:06:51
2026-11-30 00:06:52,081 fail2ban.actions        [1454]: NOTICE  [sshd] Ban 192.168.50.20
```

**En la VM Rocky.** Probamos de nuevo el SSH:

```bash
ssh cristian@192.168.50.10
```

```text
ssh: connect to host 192.168.50.10 port 22: Connection refused
```

`Connection refused` aparece al instante: la regla de fail2ban rechaza la conexión. Es un rechazo, como el `reject` de ufw que viste en el [Laboratorio 21.1](../lab21/lab21.1.md), y no un descarte con espera. El ban es solo para el puerto 22: un `ping` a la VM Debian sigue contestando.

## 5. Desbanear

Si alguien se banea por error, se lo saca a mano. **En la VM Debian:**

```bash
sudo fail2ban-client set sshd unbanip 192.168.50.20
sudo fail2ban-client status sshd | tail -n 4
```

```text
1
`- Actions
   |- Currently banned:	0
   |- Total banned:	1
   `- Banned IP list:	
```

El `1` es la cantidad de direcciones que se desbanearon. `Currently banned` vuelve a 0 y `Total banned` conserva el total histórico. Si no lo hicieras, el ban se levantaría solo a los 5 minutos del `bantime`.

**En la VM Rocky.** Comprobamos que el puerto 22 vuelve a responder. Esta orden intenta abrir una conexión TCP sin necesitar herramientas extra y imprime un mensaje si conecta:

```bash
timeout 3 bash -c '</dev/tcp/192.168.50.10/22' && echo "el 22 responde"
```

```text
el 22 responde
```

## 6. Que la red interna no se banee

Una red de administración, o la tuya, nunca debería banearse. Se agrega a `ignoreip`. Acá la red interna entera, `192.168.50.0/24`. **En la VM Debian**, editá `/etc/fail2ban/jail.local` con `sudo nano` y dejá la línea `ignoreip` así:

```text
ignoreip = 127.0.0.1/8 ::1 192.168.50.0/24
```

Probamos la configuración, reiniciamos fail2ban y comprobamos la lista:

```bash
sudo fail2ban-client -t
sudo systemctl restart fail2ban
sudo fail2ban-client get sshd ignoreip
```

```text
OK: configuration test is successful
These IP addresses/networks are ignored:
|- 127.0.0.0/8
|- 192.168.50.0/24
`- ::1
```

**En la VM Rocky.** Repetimos el ataque, dos veces seguidas, con contraseñas equivocadas:

```bash
ssh cristian@192.168.50.10
ssh cristian@192.168.50.10
```

Cada una pide la contraseña tres veces y termina con `Permission denied (publickey,password).`. Después de las seis fallas, la VM Debian sigue contestando:

```bash
timeout 3 bash -c '</dev/tcp/192.168.50.10/22' && echo "el 22 responde"
```

```text
el 22 responde
```

**En la VM Debian:**

```bash
sudo fail2ban-client status sshd | tail -n 4
sudo tail -n 3 /var/log/fail2ban.log
```

```text
`- Actions
   |- Currently banned:	0
   |- Total banned:	0
   `- Banned IP list:	
2026-11-30 00:07:35,186 fail2ban.filter         [1702]: INFO    [sshd] Ignore 192.168.50.20 by ip
2026-11-30 00:07:39,226 fail2ban.filter         [1702]: INFO    [sshd] Ignore 192.168.50.20 by ip
2026-11-30 00:07:41,124 fail2ban.filter         [1702]: INFO    [sshd] Ignore 192.168.50.20 by ip
```

`Ignore 192.168.50.20 by ip` es el registro de un fallo que fail2ban vio y descartó, porque la dirección está en `ignoreip`. No hay ban. Por eso sirve para la red de administración. En un servidor real, la dirección que pongas ahí es la de quien te conecta, y no se prueba el ataque desde ella.

> [!NOTE]
> No deshagas nada: dejá fail2ban como está. Si querés ver otra vez el ban en un próximo ensayo, sacá `192.168.50.0/24` de `ignoreip` y reiniciá fail2ban. Para quitar fail2ban del todo: `sudo apt purge fail2ban`.

## Resumen del laboratorio

- fail2ban lee los registros, cuenta los fallos por dirección y bloquea con el firewall a quien pasa el límite. Cada servicio es una jaula; en Debian la de `sshd` viene encendida y lee el journal.
- Los valores se cambian en `/etc/fail2ban/jail.local`, nunca en `jail.conf`: `maxretry` (fallos permitidos), `findtime` (ventana) y `bantime` (duración del ban). `fail2ban-client -t` prueba la configuración antes de reiniciar.
- `fail2ban-client status sshd` muestra los fallos, los baneados y su lista. La regla del ban se ve con `sudo nft list ruleset` y la acción queda en `/var/log/fail2ban.log`.
- Para quien está baneado el puerto 22 da `Connection refused`, pero el resto de los puertos y el `ping` siguen andando.
- `fail2ban-client set sshd unbanip DIRECCIÓN` saca un ban a mano.
- `ignoreip` lista las direcciones que nunca se banean. La red de administración va ahí.
- Nunca se prueba desde el equipo anfitrión: con la NAT de VirtualBox llegaría `10.0.2.2` y el ban dejaría sin SSH a la VM.

## Enlaces útiles y referencias

- Ayuda: `man fail2ban-client`, `man jail.conf`, `man nft`.
- Clase 23: [presentación](https://linux.idepba.com.ar/clase23.html).
- Anterior: [Laboratorio 22.2 - VPN con WireGuard entre Debian y Rocky](lab22.2.md).

-----

<p align="center">
<img src="../img/logos.footer.gray.webp">
</p>
