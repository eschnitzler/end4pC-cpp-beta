#!/bin/sh
# Lens results can depend on the browser session that submitted the image.
capture=${1:?expected a screenshot path}

page=
fail() {
    rm -f -- "$capture" ${page:+"$page"}
    notify-send -a end4pC 'Google Lens' 'Could not open Google Lens'
    exit 1
}

open_browser() {
    browser=$(xdg-settings get default-web-browser 2>/dev/null) || browser=
    if [ -n "$browser" ] && gtk-launch -- "$browser" "$page"; then
        return 0
    fi
    fallback=$(xdg-mime query default x-scheme-handler/https 2>/dev/null) || return 1
    [ -n "$fallback" ] && [ "$fallback" != "$browser" ] && gtk-launch -- "$fallback" "$page"
}

# Submit from a private, blank handoff page so Lens returns the result in the
# same browser session.
page=$(mktemp "${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/end4pc-lens-XXXXXX.html") || fail
{
    cat <<'HTML' &&
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="color-scheme" content="light dark">
<title>Google Lens</title>
</head>
<body>
<noscript>Google Lens requires JavaScript.</noscript>
<form method="post" enctype="multipart/form-data" action="https://lens.google.com/v3/upload" hidden>
    <input type="file" name="encoded_image">
</form>
<script id="crop" type="application/octet-stream">
HTML
    base64 -w 0 < "$capture" &&
    cat <<'HTML'
</script>
<script>
if (!history.state?.submitted) {
    try {
        const decoded = atob(document.getElementById('crop').textContent);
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
        document.body.textContent = 'Could not start Google Lens.';
    }
}
</script>
</body>
</html>
HTML
} > "$page" || fail

open_browser || fail
rm -f -- "$capture"
# The browser may still be starting when its launcher returns.
(sleep 120; rm -f -- "$page") </dev/null >/dev/null 2>&1 &
