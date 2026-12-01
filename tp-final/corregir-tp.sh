#!/usr/bin/env bash
# Corrector del TP final del curso GNU/Linux.
# Se corre dentro de la VM Debian 13 del TP: sudo bash corregir-tp.sh
# Revisa los 12 puntos de la consigna y genera el archivo de entrega.
VERSION="2026-12-01"

# Salidas en inglés y parseables, y bash cuenta bien los caracteres UTF-8
export LC_ALL=C.UTF-8
export PATH="$PATH:/usr/sbin:/sbin"

if [ "$EUID" -ne 0 ]; then
  echo "Corré el corrector con sudo: sudo bash corregir-tp.sh"
  exit 1
fi

OS_ID=$(sed -n 's/^ID=//p' /etc/os-release 2>/dev/null | tr -d '"' | head -n1)
OS_VER=$(sed -n 's/^VERSION_ID=//p' /etc/os-release 2>/dev/null | tr -d '"' | head -n1)
if [ "$OS_ID" != "debian" ] || [ "$OS_VER" != "13" ]; then
  echo "El TP es en Debian 13 y este sistema no lo es. No se revisa nada."
  exit 1
fi

# Colores solo si la salida es una terminal
if [ -t 1 ]; then
  VERDE=$'\033[32m'
  ROJO=$'\033[31m'
  FIN=$'\033[0m'
else
  VERDE=""
  ROJO=""
  FIN=""
fi

# Usuario administrador: SUDO_USER, o el primer UID >= 1000 del grupo sudo
ADMIN=""
if [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != "root" ] && getent passwd "$SUDO_USER" > /dev/null; then
  ADMIN="$SUDO_USER"
else
  miembros=$(getent group sudo | cut -d: -f4)
  IFS=',' read -r -a lista <<< "$miembros"
  for u in "${lista[@]}"; do
    [ -n "$u" ] || continue
    uid=$(id -u "$u" 2>/dev/null) || continue
    if [ "$uid" -ge 1000 ]; then
      ADMIN="$u"
      break
    fi
  done
fi
ADMIN_HOME=""
if [ -n "$ADMIN" ]; then
  ADMIN_HOME=$(getent passwd "$ADMIN" | cut -d: -f6)
fi

echo "Corrector del TP final (versión $VERSION)"
if [ -n "$ADMIN" ]; then
  echo "Usuario detectado: $ADMIN"
else
  echo "Usuario detectado: ninguno"
fi
echo

# --- Registro de resultados ---
ROTULOS=()
ESTADOS=()
PISTAS=()
HINT=""

# Uso: punto "rótulo" funcion_de_chequeo
punto() {
  local rotulo="$1" fn="$2"
  HINT=""
  if "$fn"; then
    ESTADOS+=("ok")
    PISTAS+=("")
  else
    ESTADOS+=("falta")
    PISTAS+=("$HINT")
  fi
  ROTULOS+=("$rotulo")
}

# --- Chequeos ---
chk_particiones() {
  local mp src tipo
  HINT="/home y /var tienen que ser particiones propias y comunes, sin LVM. Se arman en la instalación (clase 3 y clase 12)."
  for mp in /home /var; do
    src=$(findmnt -n -o SOURCE --mountpoint "$mp" 2>/dev/null | head -n1)
    [ -n "$src" ] || return 1
    tipo=$(lsblk -no TYPE "$src" 2>/dev/null | head -n1)
    [ "$tipo" = "part" ] || return 1
  done
  return 0
}

chk_hostname() {
  HINT="El nombre de equipo tiene que ser tp-<apellido>, en minúsculas. Se elige en la instalación, y también se puede cambiar sin reinstalar."
  [[ "$(hostname)" =~ ^tp-[a-z0-9-]+$ ]]
}

chk_usuario() {
  HINT="Hace falta un usuario con UID desde 1000 y en el grupo sudo (clase 8)."
  [ -n "$ADMIN" ] || return 1
  local uid
  uid=$(id -u "$ADMIN" 2>/dev/null) || return 1
  [ "$uid" -ge 1000 ] || return 1
  id -nG "$ADMIN" 2>/dev/null | tr ' ' '\n' | grep -qx sudo
}

chk_root() {
  local linea clave
  HINT="La contraseña de root tiene que estar bloqueada, no vacía (clase 8)."
  linea=$(getent shadow root) || return 1
  clave=${linea#root:}
  clave=${clave%%:*}
  [[ "$clave" == '!'* || "$clave" == '*'* ]]
}

chk_paquetes() {
  local salida pendientes
  salida=$(timeout 180 apt-get update -qq 2>&1)
  if [ $? -ne 0 ] || grep -Eq '^(Err:|E:)|Failed to fetch' <<< "$salida"; then
    HINT="No hay conexión a internet para consultar las actualizaciones."
    return 1
  fi
  pendientes=$(apt list --upgradable 2>/dev/null | grep -v '^Listing' | grep -c .)
  HINT="Quedan paquetes por actualizar (clase 11)."
  [ "$pendientes" -eq 0 ]
}

chk_autoupd() {
  HINT="unattended-upgrades tiene que estar instalado, activo y con la actualización diaria habilitada (clase 16)."
  [ "$(dpkg-query -W -f='${Status}' unattended-upgrades 2>/dev/null)" = "install ok installed" ] || return 1
  [ "$(systemctl is-active unattended-upgrades 2>/dev/null)" = "active" ] || return 1
  apt-config dump 2>/dev/null | grep -Eq '^APT::Periodic::Unattended-Upgrade "1";'
}

# sshd -T se lee una sola vez
SSHD_OK=0
SSHD_T=""
if command -v sshd > /dev/null 2>&1; then
  if SSHD_T=$(sshd -T 2>/dev/null); then
    if systemctl is-active --quiet ssh.service 2>/dev/null || systemctl is-active --quiet ssh.socket 2>/dev/null; then
      SSHD_OK=1
    fi
  fi
fi

chk_ssh_root() {
  HINT="Revisá que el servidor SSH esté instalado y activo, y que no deje entrar a root (clase 18)."
  [ "$SSHD_OK" -eq 1 ] || return 1
  grep -qx 'permitrootlogin no' <<< "$SSHD_T"
}

chk_ssh_clave() {
  HINT="Revisá que el servidor SSH esté instalado y activo, y que solo deje entrar con clave: ni contraseña ni teclado interactivo (clase 18)."
  [ "$SSHD_OK" -eq 1 ] || return 1
  grep -qx 'passwordauthentication no' <<< "$SSHD_T" || return 1
  grep -qx 'kbdinteractiveauthentication no' <<< "$SSHD_T"
}

# Líneas "Accepted publickey" del journal, por servicio y por identificador
journal_publickey() {
  {
    journalctl --no-pager -o short-iso -u ssh.service -u 'ssh@*.service' 2>/dev/null
    journalctl --no-pager -o short-iso -t sshd -t sshd-session 2>/dev/null
  } | grep 'Accepted publickey for' | sort -u
}

chk_ingreso() {
  HINT="Entrá por SSH con tu clave desde el anfitrión y volvé a correr el corrector (clase 18)."
  [ -n "$ADMIN" ] || { HINT="Primero hace falta el usuario administrador."; return 1; }
  journal_publickey | grep -qF "Accepted publickey for $ADMIN "
}

UFW_ST=""
if command -v ufw > /dev/null 2>&1; then
  UFW_ST=$(ufw status verbose 2>/dev/null)
fi
RE_SSH='^(22|22/tcp|OpenSSH)( \(v6\))?[[:space:]]+'

chk_ufw() {
  HINT="ufw tiene que estar activo, con la entrada denegada por default y SSH permitido (clase 22)."
  [ -n "$UFW_ST" ] || return 1
  grep -q '^Status: active' <<< "$UFW_ST" || return 1
  grep -Eq '^Default: deny \(incoming\)' <<< "$UFW_ST" || return 1
  grep -Eq "${RE_SSH}(ALLOW|LIMIT)" <<< "$UFW_ST"
}

chk_limite() {
  HINT="Hace falta un límite de intentos en SSH, con ufw (clase 22) o con fail2ban (clase 23)."
  if [ -n "$UFW_ST" ] && grep -Eq "${RE_SSH}LIMIT" <<< "$UFW_ST"; then
    return 0
  fi
  command -v fail2ban-client > /dev/null 2>&1 && fail2ban-client status sshd > /dev/null 2>&1
}

chk_bitacora() {
  local f="$ADMIN_HOME/bitacora.txt" linea n actual=0 palabras
  local -A texto=([1]="" [2]="" [3]="")
  HINT="Falta bitacora.txt en el home del usuario administrador (consigna, punto 6)."
  [ -n "$ADMIN" ] && [ -f "$f" ] || return 1
  while IFS= read -r linea || [ -n "$linea" ]; do
    linea=${linea%$'\r'}
    if [[ "$linea" =~ ^[[:space:]]*([123])[.\)](.*)$ ]]; then
      n=${BASH_REMATCH[1]}
      if [ "$n" -gt "$actual" ]; then
        actual=$n
        texto[$n]="${BASH_REMATCH[2]}"
        continue
      fi
    fi
    if [ "$actual" -gt 0 ]; then
      texto[$actual]+=" $linea"
    fi
  done < "$f"
  for n in 1 2 3; do
    palabras=$(wc -w <<< "${texto[$n]}")
    if [ "$palabras" -lt 5 ]; then
      HINT="La respuesta $n de la bitácora falta o es muy corta. Numerá las respuestas 1., 2. y 3., con unas líneas cada una (consigna, punto 6)."
      return 1
    fi
  done
  return 0
}

# --- Ejecución ---
echo "Revisando actualizaciones, necesita internet..."
echo

if [ -n "$ADMIN" ]; then
  ROT_USUARIO="Usuario administrador ($ADMIN)"
else
  ROT_USUARIO="Usuario administrador"
fi

punto "Particiones /home y /var" chk_particiones
punto "Nombre de equipo" chk_hostname
punto "$ROT_USUARIO" chk_usuario
punto "Cuenta root deshabilitada" chk_root
punto "Paquetes al día" chk_paquetes
punto "Actualizaciones automáticas" chk_autoupd
punto "SSH: root no entra" chk_ssh_root
punto "SSH: solo con clave" chk_ssh_clave
punto "SSH: ingreso con clave registrado" chk_ingreso
punto "Firewall con regla por default" chk_ufw
punto "Límite de intentos" chk_limite
punto "Bitácora" chk_bitacora

# --- Pantalla y texto plano ---
PLANO=""
FALTAN=0
FALTAN_LISTA=()
for i in "${!ROTULOS[@]}"; do
  r="${ROTULOS[$i]}"
  relleno=$((36 - ${#r}))
  [ "$relleno" -lt 1 ] && relleno=1
  esp=$(printf '%*s' "$relleno" "")
  if [ "${ESTADOS[$i]}" = "ok" ]; then
    echo "${r}${esp}${VERDE}[ok]${FIN}"
    PLANO+="${r}${esp}[ok]"$'\n'
  else
    echo "${r}${esp}${ROJO}[falta]${FIN}"
    PLANO+="${r}${esp}[falta]"$'\n'
    echo "  -> ${PISTAS[$i]}"
    FALTAN=$((FALTAN + 1))
    FALTAN_LISTA+=("$r")
  fi
done
echo

if [ "$FALTAN" -eq 0 ]; then
  echo "Están los 12 puntos."
  ESTADO="completo"
else
  ESTADO="incompleto"
  if [ "$FALTAN" -eq 1 ]; then
    printf 'Falta 1 punto. ¿Generar igual el archivo de entrega? [s/N] '
  else
    printf 'Faltan %d puntos. ¿Generar igual el archivo de entrega? [s/N] ' "$FALTAN"
  fi
  RESP=""
  read -r RESP || true
  [ -t 0 ] || echo
  case "$RESP" in
    s | S | si | sí) ;;
    *)
      echo "Corregí lo que falta y volvé a correr el corrector."
      exit 1
      ;;
  esac
fi

# --- Datos del alumno ---
pedir() {
  # pedir "Pregunta": deja el valor en RESPUESTA
  local texto="$1" valor
  while true; do
    printf '%s: ' "$texto"
    if ! read -r valor; then
      echo
      echo "No se recibió el dato. Se cancela la entrega."
      exit 1
    fi
    [ -t 0 ] || echo
    valor=$(sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' <<< "$valor")
    if [ -z "$valor" ]; then
      echo "No puede quedar vacío."
      continue
    fi
    if [ -z "$(normalizar "$valor")" ]; then
      echo "Escribilo con letras."
      continue
    fi
    RESPUESTA="$valor"
    return 0
  done
}

# Minúsculas, sin tildes, espacios a guiones, solo [a-z0-9-]
normalizar() {
  sed -e 's/[áàâäÁÀÂÄ]/a/g' -e 's/[éèêëÉÈÊË]/e/g' -e 's/[íìîïÍÌÎÏ]/i/g' \
      -e 's/[óòôöÓÒÔÖ]/o/g' -e 's/[úùûüÚÙÛÜ]/u/g' -e 's/[ñÑ]/n/g' <<< "$1" \
    | tr '[:upper:]' '[:lower:]' \
    | tr '[:space:]_' '--' \
    | tr -cd 'a-z0-9-' \
    | tr -s '-' \
    | sed -e 's/^-//' -e 's/-$//'
}

echo
echo "Datos para el archivo de entrega."
pedir "Nombre";   NOMBRE="$RESPUESTA"
pedir "Apellido"; APELLIDO="$RESPUESTA"

BASE="$(normalizar "$NOMBRE").$(normalizar "$APELLIDO")"

if [ -z "$ADMIN" ]; then
  echo "No hay usuario administrador: el archivo de entrega no se puede crear en su home."
  exit 1
fi

# --- Armado de la entrega ---
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
RAIZ="$TMP/$BASE"
SIS="$RAIZ/sistema"
mkdir -p "$SIS"

{
  echo "Estado: $ESTADO"
  echo
  printf '%s' "$PLANO"
  if [ "$FALTAN" -gt 0 ]; then
    echo
    echo "Faltan:"
    for r in "${FALTAN_LISTA[@]}"; do
      echo "- $r"
    done
  fi
} > "$RAIZ/resultado.txt"

SCRIPT_PATH=$(readlink -f "${BASH_SOURCE[0]}")
{
  echo "Nombre: $NOMBRE"
  echo "Apellido: $APELLIDO"
  echo "Usuario: $ADMIN"
  echo "Fecha: $(date -Is)"
  echo "Versión del script: $VERSION"
  echo "sha256 del script: $(sha256sum "$SCRIPT_PATH" 2>/dev/null | cut -d' ' -f1)"
} > "$RAIZ/datos.txt"

# Guarda la salida (y el error) de un comando en sistema/<archivo>
guardar() {
  local archivo="$1"
  shift
  "$@" > "$SIS/$archivo" 2>&1 || true
}

info_fs() {
  local mp src salida
  for mp in / /home /var; do
    echo "== $mp"
    src=$(findmnt -n -o SOURCE --mountpoint "$mp" 2>/dev/null | head -n1)
    if [ -z "$src" ]; then
      echo "no es un punto de montaje"
      continue
    fi
    echo "origen: $src"
    salida=$(tune2fs -l "$src" 2>&1)
    grep -E 'Filesystem (UUID|created)' <<< "$salida" || echo "$salida"
  done
}

huellas_host() {
  local k
  for k in /etc/ssh/ssh_host_*_key.pub; do
    [ -e "$k" ] || { echo "no hay claves de host"; return; }
    ssh-keygen -lf "$k"
  done
}

huellas_authorized() {
  ssh-keygen -lf "$ADMIN_HOME/.ssh/authorized_keys"
}

fail2ban_estado() {
  if command -v fail2ban-client > /dev/null 2>&1; then
    fail2ban-client status sshd
  else
    echo "fail2ban no instalado"
  fi
}

unattended_estado() {
  echo "is-enabled: $(systemctl is-enabled unattended-upgrades 2>&1)"
  echo "is-active: $(systemctl is-active unattended-upgrades 2>&1)"
}

periodic() {
  apt-config dump | grep '^APT::Periodic'
}

guardar os-release.txt cat /etc/os-release
guardar lsblk-f.txt lsblk -f
guardar findmnt.txt findmnt -l -o TARGET,SOURCE,FSTYPE,UUID
guardar sistemas-de-archivos-uuid-fecha.txt info_fs
guardar hostnamectl.txt hostnamectl
guardar machine-id.txt cat /etc/machine-id
guardar huellas-claves-host.txt huellas_host
guardar id-usuario.txt id "$ADMIN"
guardar grupo-sudo.txt getent group sudo
guardar passwd-S-root.txt passwd -S root
guardar apt-upgradable.txt apt list --upgradable
guardar apt-periodic.txt periodic
guardar unattended-upgrades-estado.txt unattended_estado
guardar sshd-T.txt sshd -T
guardar ssh-accepted-publickey.txt journal_publickey
guardar authorized-keys-huellas.txt huellas_authorized
guardar ufw-status-verbose.txt ufw status verbose
guardar fail2ban-sshd.txt fail2ban_estado
guardar bitacora.txt cat "$ADMIN_HOME/bitacora.txt"

DESTINO="$ADMIN_HOME/$BASE.tar.gz"
tar -C "$TMP" -czf "$TMP/entrega.tar.gz" "$BASE"
mv -f "$TMP/entrega.tar.gz" "$DESTINO"
chown "$ADMIN:$(id -gn "$ADMIN")" "$DESTINO"
chmod 644 "$DESTINO"

echo
echo "Archivo de entrega: $DESTINO"
echo "sha256: $(sha256sum "$DESTINO" | cut -d' ' -f1)"
echo "Copialo a tu equipo con scp y subilo a Moodle junto con el sha256, como explica la consigna."
