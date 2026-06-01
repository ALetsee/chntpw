#!/bin/bash

if [ "$EUID" -ne 0 ]; then
  echo "[-] Este script debe ejecutarse con sudo."
  exit 1
fi

if ! command -v chntpw &> /dev/null; then
  echo "[*] chntpw no está instalado. Instalándolo automáticamente..."
  apt update &>/dev/null && apt install chntpw -y &>/dev/null
  
  # Verificar si se instaló correctamente
  if ! command -v chntpw &> /dev/null; then
    echo "[-] Error: No se pudo instalar chntpw. Verifica tu conexión a internet."
    exit 1
  else
    echo "[+] chntpw instalado con éxito."
  fi
fi

echo "[*] Buscando el archivo SAM de Windows."
SAM_PATH=$(find /media /mnt -iname "SAM" -path "*/Windows/System32/config/*" 2>/dev/null | head -n 1)

if [ -z "$SAM_PATH" ]; then
    for mount_point in /media/mint/* /media/*/*; do
        if [ -d "$mount_point/Windows/System32/config" ]; then
            SAM_PATH="$mount_point/Windows/System32/config/SAM"
            break
        fi
    done
fi

if [ -z "$SAM_PATH" ] || [ ! -f "$SAM_PATH" ]; then
  echo "[-] No se encontró el archivo SAM. Asegúrate de haber montado el disco de Windows desde el gestor de archivos."
  exit 1
fi

CONFIG_DIR=$(dirname "$SAM_PATH")
echo "[+] Archivo SAM detectado en: $SAM_PATH"
echo "[*] Cargando usuarios y privilegios"
echo ""

mapfile -t DETALLES_USUARIOS < <(chntpw -l "$SAM_PATH" 2>/dev/null | awk -F '|' '/^\|/ {
    gsub(/^[ \t]+|[ \t]+$/, "", $2); # Limpiar usuario
    gsub(/^[ \t]+|[ \t]+$/, "", $4); # Limpiar columna Admin
    if ($2 != "" && $2 != "Username") {
        rol = ($4 ~ /\*/) ? "Administrador" : "Usuario Estándar";
        print $2 "|" rol
    }
}')

if [ ${#DETALLES_USUARIOS[@]} -eq 0 ]; then
  echo "[-] Error: No se pudieron extraer los usuarios del archivo SAM."
  exit 1
fi

echo "[*] Usuarios detectados en el sistema:"
for i in "${!DETALLES_USUARIOS[@]}"; do
  IFS="|" read -r UNAME UROL <<< "${DETALLES_USUARIOS[$i]}"
  echo " [$((i+1))] $UNAME ($UROL)"
done
echo " [0] Salir"
echo ""

while true; do
  read -p "Selecciona el número del usuario: " OPCON
  
  if [[ "$OPCON" =~ ^[0-9]+$ ]]; then
    if [ "$OPCON" -eq 0 ]; then
      echo "[*] Saliendo sin realizar cambios."
      exit 0
    elif [ "$OPCON" -le "${#DETALLES_USUARIOS[@]}" ] && [ "$OPCON" -gt 0 ]; then
      USER_INDEX=$((OPCON-1))
      USUARIO_SELECCIONADO=$(echo "${DETALLES_USUARIOS[$USER_INDEX]}" | cut -d'|' -f1)
      break
    fi
  fi
  echo "[-] Opción inválida."
done

echo ""
echo "[+] Usuario seleccionado: $USUARIO_SELECCIONADO"
echo "[*] ¿Qué deseas hacer con este user?"
echo " [1] Quitar la contraseña (dejar en blanco)"
echo " [2] Desbloquear / Habilitar cuenta"
echo " [3] Promover usuario a Administrador"
echo " [0] Cancelar y salir"
echo ""

while true; do
  read -p "Selecciona la acción a realizar: " ACCION
  case $ACCION in
    1)
      COMANDO_INTERNO="1"
      break
      ;;
    2)
      COMANDO_INTERNO="2"
      break
      ;;
    3)
      COMANDO_INTERNO="3"
      break
      ;;
    0)
      echo "[*] Operación cancelada."
      exit 0
      ;;
    *)
      echo "[-] Opción inválida."
      ;;
  esac
done

cd "$CONFIG_DIR" || exit 1

echo -e "${COMANDO_INTERNO}\nq\ny\n" | chntpw -u "$USUARIO_SELECCIONADO" SAM &>/dev/null

if [ $? -eq 0 ]; then
  echo "[+] La operación se completó correctamente sobre el usuario '$USUARIO_SELECCIONADO'."
else
  echo "[-] Hubo un problema al intentar modificar el archivo SAM."
fi
