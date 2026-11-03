#!/bin/sh
# Windows only, from Git Bash: give the conda environment the paths the Mac's has, so the README's and
# the Makefile's commands run as written. Conda's Windows layout has python.exe at the environment's
# top and everything else under Library\bin, with no bin/ at all, and an interpreter started without
# activation has no GDAL_DATA or PROJ_DATA and decodes text as cp1252. This writes
#
#   .tools/env/bin/python    python.exe with what activation would set, in UTF-8 mode
#   .tools/env/bin/make      Library\bin\make.exe (environment.yml installs it on Windows only)
#
# `make env` runs it; run it by hand after a `micromamba create`. Put .tools/env/bin on PATH for make.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
env=$root/.tools/env
[ -e "$env/python.exe" ] || { echo "windows_env.sh: no $env/python.exe; create the environment first (README, Windows)" >&2; exit 1; }
mkdir -p "$env/bin"

cat >"$env/bin/python" <<'SHIM'
#!/bin/sh
# Written by tools/windows_env.sh. -X utf8 because -I ignores PYTHONUTF8; PYTHONUTF8 for the
# subprocesses that don't pass -X themselves.
env=$(cd "$(dirname "$0")/.." && pwd)
PATH="$env:$env/Library/mingw-w64/bin:$env/Library/usr/bin:$env/Library/bin:$env/Scripts:$PATH"
CONDA_PREFIX=$env
GDAL_DATA=$env/Library/share/gdal
PROJ_DATA=$env/Library/share/proj
PROJ_NETWORK=ON
GEOTIFF_CSV=$env/Library/share/epsg_csv
CPL_ZIP_ENCODING=UTF-8
SSL_CERT_FILE=$env/Library/ssl/cacert.pem
PYTHONUTF8=1
export PATH CONDA_PREFIX GDAL_DATA PROJ_DATA PROJ_NETWORK GEOTIFF_CSV CPL_ZIP_ENCODING SSL_CERT_FILE PYTHONUTF8
exec "$env/python.exe" -X utf8 "$@"
SHIM

cat >"$env/bin/make" <<'SHIM'
#!/bin/sh
# Written by tools/windows_env.sh.
exec "$(dirname "$0")/../Library/bin/make.exe" "$@"
SHIM

chmod +x "$env/bin/python" "$env/bin/make"
echo "windows_env.sh: wrote $env/bin/python and $env/bin/make"
"$env/bin/python" -c "import sys, pdal, rasterio, cv2; print('python', sys.version.split()[0], 'utf8', sys.flags.utf8_mode, 'pdal', pdal.__version__, 'rasterio', rasterio.__version__, 'cv2', cv2.__version__)"
