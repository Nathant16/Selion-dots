#!/usr/bin/env bash

OCR_DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/serpantinum/tessdata"
OCR_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/serpantinum/ocr"
OCR_MODELS_URL="${OCR_MODELS_URL:-https://raw.githubusercontent.com/tesseract-ocr/tessdata_fast/main}"
OCR_API_URL="${OCR_API_URL:-https://api.github.com/repos/tesseract-ocr/tessdata_fast/contents/}"
OCR_WEB_URL="${OCR_WEB_URL:-https://github.com/tesseract-ocr/tessdata_fast}"
OCR_AVAILABLE_MAX_AGE_MIN=1440
OCR_BUNDLED_CODES="afr amh ara asm aze aze_cyrl bel ben bod bos bre bul cat ceb ces chi_sim chi_tra chr cos cym dan deu deu_latf div dzo ell eng enm epo est eus fao fas fil fin fra frk frm fry gla gle glg grc guj hat heb hin hrv hun hye iku ind isl ita ita_old jav jpn kan kat kat_old kaz khm kir kmr kor lao lat lav lit ltz mal mar mkd mlt mon mri msa mya nep nld nor oci ori pan pol por pus que ron rus san sin slk slv snd spa spa_old sqi srp srp_latn sun swa swe syr tam tat tel tgk tha tir ton tur uig ukr urd uzb uzb_cyrl vie yid yor"

ocr_system_dirs() {
    local d
    if [ -n "${OCR_SYS_DIRS+x}" ]; then
        local IFS=':'
        for d in $OCR_SYS_DIRS; do
            [ -d "$d" ] && printf '%s\n' "$d"
        done
        return 0
    fi
    for d in /usr/share/tessdata /usr/share/tesseract-ocr/*/tessdata /usr/local/share/tessdata; do
        [ -d "$d" ] && printf '%s\n' "$d"
    done
}

ocr_find_system_file() {
    local name="$1.traineddata" d
    while IFS= read -r d; do
        if [ -f "$d/$name" ]; then
            printf '%s\n' "$d/$name"
            return 0
        fi
    done < <(ocr_system_dirs)
    return 1
}

ocr_system_langs() {
    {
        if [ -z "${OCR_SYS_DIRS+x}" ] && command -v tesseract >/dev/null 2>&1; then
            env -u TESSDATA_PREFIX LC_ALL=C tesseract --list-langs 2>/dev/null | tail -n +2
        fi
        local d f base
        while IFS= read -r d; do
            for f in "$d"/*.traineddata; do
                [ -f "$f" ] || continue
                base="${f##*/}"
                printf '%s\n' "${base%.traineddata}"
            done
        done < <(ocr_system_dirs)
    } | awk 'NF && $0 != "osd" && $0 != "equ" && $0 !~ /_vert$/ && !seen[$0]++'
}

ocr_use_user_data() {
    compgen -G "$OCR_DATA_DIR/*.traineddata" > /dev/null || return 1
    local d f name
    while IFS= read -r d; do
        for f in "$d"/*.traineddata; do
            [ -f "$f" ] || continue
            name="${f##*/}"
            [ -e "$OCR_DATA_DIR/$name" ] || ln -s "$f" "$OCR_DATA_DIR/$name" 2>/dev/null || true
        done
    done < <(ocr_system_dirs)
    export TESSDATA_PREFIX="$OCR_DATA_DIR"
}

ocr_valid_code() {
    [[ "$1" =~ ^[a-z][a-z_]*$ ]]
}

ocr_parse_api_json() {
    python3 - "$1" <<'PY'
import json, sys
with open(sys.argv[1], encoding="utf-8") as f:
    entries = json.load(f)
if not isinstance(entries, list):
    sys.exit(1)
langs = []
for e in entries:
    if not isinstance(e, dict):
        continue
    name = e.get("name", "")
    if not name.endswith(".traineddata"):
        continue
    code = name[:-len(".traineddata")]
    if code in ("osd", "equ") or code.endswith("_vert"):
        continue
    langs.append({"code": code, "size": int(e.get("size", 0) or 0)})
if not langs:
    sys.exit(1)
print(json.dumps(langs))
PY
}

ocr_parse_web_html() {
    python3 - "$1" <<'PY'
import json, re, sys
html = open(sys.argv[1], encoding="utf-8", errors="ignore").read()
codes = set()
for raw in re.findall(r'<script[^>]*type="application/json"[^>]*>(.*?)</script>', html, re.S):
    if "traineddata" not in raw:
        continue
    try:
        data = json.loads(raw)
    except ValueError:
        continue
    stack = [data]
    while stack:
        cur = stack.pop()
        if isinstance(cur, dict):
            name = cur.get("name")
            if isinstance(name, str) and name.endswith(".traineddata"):
                codes.add(name[:-len(".traineddata")])
            stack.extend(cur.values())
        elif isinstance(cur, list):
            stack.extend(cur)
if not codes:
    for m in re.findall(r'/tessdata_fast/(?:blob|raw)/main/([a-z][a-z_]*)\.traineddata', html):
        codes.add(m)
langs = [
    {"code": c, "size": 0}
    for c in sorted(codes)
    if c not in ("osd", "equ") and not c.endswith("_vert")
]
if not langs:
    sys.exit(1)
print(json.dumps(langs))
PY
}

ocr_refresh_available() {
    local raw="$OCR_CACHE_DIR/available.raw" html="$OCR_CACHE_DIR/available.html" out="$OCR_CACHE_DIR/available.json"
    mkdir -p "$OCR_CACHE_DIR"
    if [ -n "$OCR_API_URL" ] && curl -fsS --connect-timeout 3 -m 6 "$OCR_API_URL" -o "$raw" 2>/dev/null; then
        if ocr_parse_api_json "$raw" > "$out.new" 2>/dev/null; then
            mv -f "$out.new" "$out"
            rm -f "$raw"
            return 0
        fi
        rm -f "$out.new"
    fi
    rm -f "$raw"
    if [ -n "$OCR_WEB_URL" ] && curl -fsSL --connect-timeout 4 -m 10 -A "Mozilla/5.0" "$OCR_WEB_URL" -o "$html" 2>/dev/null; then
        if ocr_parse_web_html "$html" > "$out.new" 2>/dev/null; then
            mv -f "$out.new" "$out"
            rm -f "$html"
            return 0
        fi
        rm -f "$out.new"
    fi
    rm -f "$html"
    if [ -n "$OCR_MODELS_URL" ] && curl -fsSI --connect-timeout 3 -m 5 "$OCR_MODELS_URL/eng.traineddata" >/dev/null 2>&1; then
        python3 - "$OCR_BUNDLED_CODES" > "$out.new" <<'PY' && mv -f "$out.new" "$out" && return 0
import json, sys
print(json.dumps([{"code": c, "size": 0} for c in sys.argv[1].split() if c]))
PY
        rm -f "$out.new"
    fi
    return 1
}

ocr_print_list() {
    local sys_codes sys_dirs_joined
    sys_codes="$(ocr_system_langs | tr '\n' ' ')"
    sys_dirs_joined="$(ocr_system_dirs | tr '\n' ':')"
    python3 - "$OCR_CACHE_DIR/available.json" "$OCR_DATA_DIR" "$1" "$sys_codes" "$sys_dirs_joined" <<'PY'
import json, os, sys
cache, data_dir, pending, sys_raw, sys_dirs_raw = sys.argv[1], sys.argv[2], sys.argv[3] == "1", sys.argv[4], sys.argv[5]
try:
    with open(cache, encoding="utf-8") as f:
        langs = json.load(f)
    if not isinstance(langs, list):
        langs = []
except (OSError, ValueError):
    langs = []

user_installed = set()
if os.path.isdir(data_dir):
    for n in os.listdir(data_dir):
        if not n.endswith(".traineddata"):
            continue
        p = os.path.join(data_dir, n)
        if os.path.isfile(p) and not os.path.islink(p):
            user_installed.add(n[:-len(".traineddata")])

sys_installed = {c for c in sys_raw.split() if c and c not in ("osd", "equ") and not c.endswith("_vert")}
installed = user_installed | sys_installed
sys_dirs = [d for d in sys_dirs_raw.split(":") if d]

def local_size(code):
    fname = code + ".traineddata"
    for d in [data_dir] + sys_dirs:
        p = os.path.join(d, fname)
        if os.path.isfile(p):
            try:
                return os.path.getsize(p)
            except OSError:
                pass
    return 0

known = {l["code"] for l in langs if isinstance(l, dict) and "code" in l}
for code in sorted(installed - known):
    if code in ("osd", "equ") or code.endswith("_vert"):
        continue
    langs.append({"code": code, "size": local_size(code)})

for l in langs:
    code = l["code"]
    if not l.get("size") and code in installed:
        l["size"] = local_size(code)
    l["installed"] = code in installed
    l["system"] = code in sys_installed
    l["removable"] = (code in user_installed) and (code != "eng")

print(json.dumps({"online": bool(known), "pending": pending, "languages": langs}))
PY
}

ocr_list() {
    local cache="$OCR_CACHE_DIR/available.json"
    if [ ! -s "$cache" ] || [ -n "$(find "$cache" -mmin +"$OCR_AVAILABLE_MAX_AGE_MIN" 2>/dev/null)" ]; then
        ocr_print_list 1
        ocr_refresh_available || true
    fi
    ocr_print_list 0
}

ocr_download() {
    local code="$1" dst="$OCR_DATA_DIR/$1.traineddata" sys_file
    [ -s "$dst" ] && return 0
    mkdir -p "$OCR_DATA_DIR"
    if [ "$code" = "eng" ] && sys_file="$(ocr_find_system_file eng)"; then
        ln -sf "$sys_file" "$dst" && return 0
    fi
    curl -fSL --connect-timeout 5 -m 600 "$OCR_MODELS_URL/$code.traineddata" -o "$dst.part" 2>/dev/null || { rm -f "$dst.part"; return 1; }
    [ "$(stat -c %s "$dst.part")" -gt 1024 ] || { rm -f "$dst.part"; return 1; }
    mv -f "$dst.part" "$dst"
}

ocr_install() {
    ocr_valid_code "$1" || return 2
    ocr_download eng || return 1
    ocr_download "$1"
}

ocr_remove() {
    ocr_valid_code "$1" || return 2
    [ "$1" = "eng" ] && return 0
    rm -f "$OCR_DATA_DIR/$1.traineddata"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    case "$1" in
        list) ocr_list ;;
        install) ocr_install "$2" ;;
        remove) ocr_remove "$2" ;;
        dir) printf '%s\n' "$OCR_DATA_DIR" ;;
        *) echo "Usage: ocr_langs.sh {list|install <code>|remove <code>|dir}" >&2; exit 2 ;;
    esac
fi
