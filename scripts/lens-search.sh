#!/bin/sh
# Lens results can depend on the browser session that submitted the image.
capture=${1:?expected a screenshot path}

manual_upload() {
    notify-send -a end4pC 'Google Lens' "Upload this image manually: $capture"
    xdg-open 'https://images.google.com/'
}

# The private handoff page includes the crop so it can be saved using Back
# if Lens returns an error. Use the session's runtime directory where possible.
page=$(mktemp "${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/end4pc-lens-XXXXXX.html") || {
    manual_upload
    exit
}
if ! {
    cat <<'HTML'
<!doctype html>
<html lang="en">
<meta charset="utf-8">
<title>Google Lens</title>
<h1>Google Lens</h1>
<p id="status">If Lens doesn’t show your screenshot, go back to this page for manual upload.</p>
<p>
HTML
    printf '<a download="screenshot.png" href="data:image/png;base64,'
    base64 -w 0 < "$capture" &&
    cat <<'HTML'
">Save screenshot</a> · <a href="https://images.google.com/">Open Google Images</a>
</p>
<form method="post" enctype="multipart/form-data" action="https://lens.google.com/v3/upload">
    <input type="file" name="encoded_image" hidden>
    <button type="button" id="retry">Search with Lens</button>
</form>
<script>
const crop = document.querySelector('a[download]');
const form = document.querySelector('form');
async function search() {
    try {
        const image = new Image();
        image.src = crop.href;
        await image.decode();
        const bytes = Uint8Array.from(atob(crop.href.split(',')[1]), char => char.charCodeAt(0));
        const transfer = new DataTransfer();
        transfer.items.add(new File([bytes], 'screenshot.png', {type: 'image/png'}));
        form.elements.encoded_image.files = transfer.files;
        const endpoint = new URL('https://lens.google.com/v3/upload');
        endpoint.search = new URLSearchParams({
            ep: 'cntpubb', hl: navigator.language, st: Date.now(),
            re: 'df', s: '4', vph: image.naturalHeight, vpw: image.naturalWidth,
        });
        form.action = endpoint.href;
        history.replaceState({submitted: true}, '');
        form.submit();
    } catch {
        document.getElementById('status').textContent =
            'Automatic search failed. Save the screenshot and upload it in Google Images.';
    }
}
document.getElementById('retry').addEventListener('click', search);
if (!history.state?.submitted) search();
</script>
</html>
HTML
} > "$page" || ! xdg-open "$page"; then
    rm -f -- "$page"
    manual_upload
    exit
fi

notify-send -a end4pC 'Google Lens' "Searching in your browser. For manual upload, use: $capture"
# Keep the original available briefly in case the browser skips the handoff on Back.
(sleep 900; rm -f -- "$page" "$capture") </dev/null >/dev/null 2>&1 &
