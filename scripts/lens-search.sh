#!/bin/sh
# Lens results can depend on the browser session that submitted the image.
capture=${1:?expected a screenshot path}

manual_upload() {
    notify-send -a end4pC 'Google Lens' "Upload this image manually: $capture"
    xdg-open 'https://images.google.com/'
}

open_browser() {
    browser=$(xdg-settings get default-web-browser 2>/dev/null) || browser=
    if [ -z "$browser" ]; then
        browser=$(xdg-mime query default x-scheme-handler/https 2>/dev/null) || return 1
    fi
    [ -n "$browser" ] && gtk-launch -- "$browser" "$page"
}

# Bound the lifetime of the crop even if creating or opening the handoff fails.
page=$(mktemp "${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/end4pc-lens-XXXXXX.html") || page=
(sleep 900; rm -f -- "$capture" ${page:+"$page"}) </dev/null >/dev/null 2>&1 &
if [ -z "$page" ]; then
    manual_upload
    exit
fi

# Submit from a private, blank handoff page so Lens returns the result in the
# same browser session.
if ! {
    cat <<'HTML'
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="color-scheme" content="light dark">
<title>Google Lens</title>
<noscript><style>#manual { display: block !important; }</style></noscript>
</head>
<body>
<form method="post" enctype="multipart/form-data" action="https://lens.google.com/v3/upload" hidden>
    <input type="file" name="encoded_image">
</form>
<main id="manual" hidden>
    <h1>Search the screenshot manually</h1>
HTML
    printf '<a id="crop" download="screenshot.png" href="data:image/png;base64,'
    base64 -w 0 < "$capture" &&
    cat <<'HTML'
">Save screenshot</a> · <a href="https://images.google.com/">Open Google Images</a>
</main>
<script>
const manual = document.getElementById('manual');
if (history.state?.submitted) {
    manual.hidden = false;
} else {
    try {
        const decoded = atob(document.getElementById('crop').href.split(',')[1]);
        const bytes = new Uint8Array(decoded.length);
        for (let i = 0; i < bytes.length; i++) bytes[i] = decoded.charCodeAt(i);
        const png = new DataView(bytes.buffer);
        if (png.getUint32(0) !== 0x89504e47 || png.getUint32(4) !== 0x0d0a1a0a) {
            throw new Error('Invalid PNG');
        }
        const transfer = new DataTransfer();
        transfer.items.add(new File([bytes], 'screenshot.png', {type: 'image/png'}));
        const form = document.querySelector('form');
        form.elements.encoded_image.files = transfer.files;
        const endpoint = new URL(form.action);
        endpoint.search = new URLSearchParams({
            ep: 'cntpubb', hl: navigator.language, st: Date.now(),
            re: 'df', s: '4', vph: png.getUint32(20), vpw: png.getUint32(16),
        });
        form.action = endpoint.href;
        history.replaceState({submitted: true}, '');
        form.submit();
    } catch {
        manual.hidden = false;
    }
}
</script>
</body>
</html>
HTML
} > "$page" || ! open_browser; then
    rm -f -- "$page"
    manual_upload
    exit
fi
