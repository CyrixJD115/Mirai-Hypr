#!/usr/bin/env bash
# lens-search.sh [--provider lens|saucenao] <image>|--file|--clipboard|--region WxH+X+Y
# Region mode reads a PNG from stdin. The browser posts the image itself so
# results stay in its session and no public image host is involved.
set -euo pipefail
umask 077

fail() {
    echo "Image search: $1" >&2
    timeout 3 notify-send -a 'Image search' 'Image search failed' "$1" || true
    exit 1
}

provider=lens
if [[ ${1:-} == --provider ]]; then
    [[ -n ${2:-} ]] || fail 'Missing image search provider.'
    provider=$2
    shift 2
fi
case "$provider" in
    lens) name='Google Lens'; field=encoded_image; endpoint='https://lens.google.com/v3/upload?ep=ccm&s=&st=' ;;
    saucenao) name='SauceNAO'; field=file; endpoint='https://saucenao.com/search.php' ;;
    *) fail 'Choose Google Lens or SauceNAO for local images.' ;;
esac

choose_file() {
    local title="Search with $name"
    if command -v zenity >/dev/null; then
        zenity --file-selection --title="$title" --file-filter='Pictures | *.png *.jpg *.jpeg *.webp *.avif *.gif *.bmp *.tif *.tiff' --file-filter='All files | *'
    elif command -v kdialog >/dev/null; then
        kdialog --title "$title" --getopenfilename "$HOME/Pictures" 'image/*'
    else
        return 127
    fi
}

# Force a raster decoder and pass image bytes, never a user filename, to
# ImageMagick. Only the first frame is submitted. Strip EXIF including GPS.
crop=()
case "${1:-}" in
    --region)
        [[ ${2:-} =~ ^[1-9][0-9]*x[1-9][0-9]*\+[0-9]+\+[0-9]+$ ]] || fail 'Select a non-empty area.'
        crop=(-crop "$2" +repage)
        mime=image/png
        ;;
    --clipboard)
        command -v wl-paste >/dev/null || fail 'Install wl-clipboard to search copied images.'
        types=$(timeout 4 wl-paste --list-types) || fail 'Could not read the clipboard.'
        mime=$(grep -m1 -E '^image/(png|jpeg|webp|gif|avif|bmp|tiff)$' <<< "$types") || fail 'Copy an image before searching the clipboard.'
        ;;
    *)
        img=${1:-}
        if [[ $img == --file ]]; then
            img=$(choose_file) || {
                [[ $? == 1 ]] && exit 0 # chooser cancelled
                fail 'Install zenity or kdialog to choose an image.'
            }
        fi
        [[ -f $img && -s $img && -r $img ]] || fail 'Could not read the image file.'
        mime=$(file -Lb --mime-type -- "$img") || fail 'Could not identify the image file.'
        exec < "$img"
        ;;
esac
case "$mime" in
    image/png|image/jpeg|image/webp|image/gif|image/avif|image/bmp|image/tiff) decoder=${mime#image/} ;;
    *) fail 'Select a PNG, JPEG, WebP, GIF, AVIF, BMP or TIFF image.' ;;
esac

work=$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/furarchy-image.XXXXXXXX") || fail 'Could not prepare a private upload.'
trap 'rm -rf -- "$work"' EXIT
page=$work/search.html
prepare() {
    timeout 20 magick -limit memory 256MiB -limit disk 512MiB "$decoder:-[0]" "${crop[@]}" \
        -auto-orient -strip -resize '2400x2400>' -depth 8 "$work/image.png"
}
if [[ $1 == --clipboard ]]; then
    timeout 8 wl-paste --no-newline --type "$mime" | prepare || fail 'Could not decode the copied image.'
else
    prepare || fail 'Could not prepare the image. Check that ImageMagick is installed.'
fi

# Keep interface captures lossless. Re-encode large photos to bound the
# size of the local HTML document and avoid large uploads.
ext=png
if (( $(stat -c %s "$work/image.png") > 4194304 )); then
    timeout 10 magick "$work/image.png" -background white -alpha remove -quality 92 "$work/image.jpeg" || fail 'Could not reduce the image size.'
    ext=jpeg
fi
{
    cat <<HTML
<!doctype html>
<html><head><meta charset="utf-8"><title>$name</title>
<meta name="color-scheme" content="dark light">
<meta name="referrer" content="no-referrer">
<style>
  body { min-height:100vh; margin:0; display:grid; place-items:center; font:15px system-ui,sans-serif }
</style></head>
<body>
<p id="status">Uploading to $name…</p>
<noscript>Enable JavaScript to upload the selected image.</noscript>
<form id="upload" method="POST" enctype="multipart/form-data" hidden>
<input type="file" name="$field" id="image">
HTML
    if [[ $provider == saucenao ]]; then
        echo '<input type="hidden" name="hide" value="3">'
    fi
    printf '%s' '</form><script>try {
const bin = atob("'
    base64 -w0 "$work/image.$ext"
    cat <<HTML
");
const bytes = new Uint8Array(bin.length);
for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
const transfer = new DataTransfer();
transfer.items.add(new File([bytes], "image.$ext", { type: "image/$ext" }));
document.getElementById("image").files = transfer.files;
const form = document.getElementById("upload");
form.action = "$endpoint" + ("$provider" === "lens" ? Date.now() : "");
form.submit();
} catch {
  document.getElementById("status").textContent = "This browser could not send the image to $name.";
}
</script></body></html>
HTML
} > "$page"
rm -f -- "$work/image.png" "$work/image.jpeg"
# Some browser launchers stay attached for the life of a window. Start
# expiry first, and clean up immediately on an opener failure.
setsid -f sh -c 'sleep 60; rm -rf -- "$1"' sh "$work" </dev/null >/dev/null 2>&1
xdg-open "$page" </dev/null || fail 'Could not open the search in your default browser.'
trap - EXIT
