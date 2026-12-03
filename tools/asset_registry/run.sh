SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
INTERFACE=""
PORT=""

usage() {
    cat <<EOF
Usage: $(basename "$0") [options]

Run migrations, seed the dev admin user, then start the dev server.

Options:
  -n, --interface IFACE    Interface for the dev server (required)
  -p, --port PORT          Port for the dev server (required)
  -h, --help               Show this help and exit
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        -n|--interface) INTERFACE="$2"; shift 2 ;;
        -p|--port)      PORT="$2"; shift 2 ;;
        -h|--help)      usage; exit 0 ;;
        *)              echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
    esac
done

# Required arguments
[ -n "$INTERFACE" ] || { echo "Missing required option: -n/--interface" >&2; usage >&2; exit 1; }
[ -n "$PORT" ]      || { echo "Missing required option: -p/--port" >&2; usage >&2; exit 1; }

mkdir -p $SCRIPT_DIR/data
NEW_DATABASE=""
[ -f $SCRIPT_DIR/data/db.sqlite3 ] || NEW_DATABASE=1

python $SCRIPT_DIR/manage.py migrate
# Dev-only admin user for the Django admin dashboard at /admin/. A database
# from an earlier start has it already.
if [ -n "$NEW_DATABASE" ]; then
    DJANGO_SUPERUSER_USERNAME=admin DJANGO_SUPERUSER_PASSWORD=admin \
    DJANGO_SUPERUSER_EMAIL=admin@example.com \
    python $SCRIPT_DIR/manage.py createsuperuser --noinput
fi
exec python -u "$SCRIPT_DIR/manage.py" runserver "$INTERFACE:$PORT"
