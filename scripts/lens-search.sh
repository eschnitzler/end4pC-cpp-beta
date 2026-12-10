#!/bin/sh
# Send the crop directly to Lens. This browser endpoint is undocumented, so
# retain the file for a manual upload if it stops returning a results URL.
capture=${1:?expected a screenshot path}

notify-send -a end4pC 'Google Lens' 'Uploading the selected area directly to Google'
if result=$(curl -q --fail --silent --max-time 20 --output /dev/null \
    --write-out '%{redirect_url}' \
    --form 'encoded_image=@-;filename=capture.png;type=image/png' \
    'https://lens.google.com/v3/upload' < "$capture"); then
    case "$result" in
        'https://www.google.com/search?'* | 'https://lens.google.com/search?'*)
            if xdg-open "$result"; then
                rm -f -- "$capture"
                exit 0
            fi
            ;;
    esac
fi

notify-send -a end4pC 'Google Lens' "Automatic search failed. Upload this image manually: $capture"
xdg-open 'https://images.google.com/'
